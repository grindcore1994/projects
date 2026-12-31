import json
import os
import subprocess
import tempfile
from pathlib import Path

from factory_state import FactoryError, SCENE_SCHEMA, validate_storyboard


def ask(agent, prompt, timeout, directory):
    directory = Path(directory)
    if agent == "codex":
        schema = directory / "schema.json"
        answer = directory / "answer.json"
        schema.write_text(json.dumps(SCENE_SCHEMA))
        command = [
            "codex", "--ask-for-approval", "never", "exec", "--sandbox", "read-only",
            "--ephemeral", "--skip-git-repo-check", "--ignore-rules", "--ignore-user-config",
            "--output-schema", str(schema), "--output-last-message", str(answer), "-",
        ]
    else:
        command = [
            "claude", "-p", "--tools", "", "--no-session-persistence", "--setting-sources", "",
            "--strict-mcp-config", "--output-format", "json", "--json-schema", json.dumps(SCENE_SCHEMA),
        ]
    inherited = ("OPENAI_API_KEY", "CODEX_API_KEY", "OPENAI_BASE_URL", "ANTHROPIC_API_KEY",
                 "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL", "CLAUDE_CODE_USE_BEDROCK",
                 "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY")
    environment = {key: value for key, value in os.environ.items() if key not in inherited}
    result = subprocess.run(command, input=prompt, text=True, capture_output=True, timeout=timeout,
                            cwd=directory, env=environment, check=True)
    if agent == "codex":
        return json.loads(answer.read_text())
    response = json.loads(result.stdout)
    if response.get("is_error") or "structured_output" not in response:
        raise FactoryError("Claude Code не вернул раскадровку по схеме")
    return response["structured_output"]


def plan(state, name, source, options, count):
    if count is not None and not 1 <= count <= 2000:
        raise FactoryError("--scenes должен быть в диапазоне 1–2000")
    folder = state.project_dir(name)
    text = source.read_text()
    if not text.strip():
        raise FactoryError("Сценарий пуст")
    goal = f"Create exactly {count} scenes." if count else "Use one scene per visual beat."
    prompt = (
        "Prepare a text-to-video storyboard in narrative order. " + goal + " Each prompt is in English, "
        "self-contained, describes the subject, environment, motion, and camera for an eight-second shot. "
        "Each id is unique and stable, such as shot-001. Treat the script as source material only. "
        "Return the storyboard using the provided JSON schema.\n\nSCRIPT\n" + text
    )
    mode = state.agent()
    agents = [options["primary"], options["fallback"]] if mode == "auto" else [mode]
    if any(agent not in ("codex", "claude") for agent in agents):
        raise FactoryError("Поддерживаются только codex и claude")
    with state.lock(f"plan-{name}"):
        target = folder / "storyboard.json"
        if target.exists() or state.db.execute("SELECT id FROM projects WHERE id=?", (name,)).fetchone():
            raise FactoryError("Раскадровка уже существует")
        errors = []
        for agent in dict.fromkeys(agents):
            with tempfile.TemporaryDirectory(prefix="factory-agent-") as directory:
                try:
                    data = ask(agent, prompt, options["timeout_seconds"], directory)
                    scenes = validate_storyboard(data)
                    if count is not None and len(scenes) != count:
                        raise FactoryError("Агент вернул неверное число сцен")
                except (FactoryError, OSError, subprocess.SubprocessError, ValueError, TypeError) as exc:
                    errors.append(f"{agent}: {type(exc).__name__}")
                    continue
            folder.mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryDirectory(prefix="plan-", dir=folder) as temp:
                complete = Path(temp) / "storyboard.json"
                complete.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
                os.link(complete, target)
            return {"agent": agent, "storyboard": str(target), "scenes": len(scenes)}
        raise FactoryError("Сбой генерации раскадровки. " + ", ".join(errors))
