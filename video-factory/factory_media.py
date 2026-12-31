import hashlib
import http.client
import json
import math
import shutil
import subprocess
import tempfile
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import ProxyHandler, Request, build_opener

from factory_state import FactoryError, ROOT


class Unavailable(FactoryError):
    pass


class VideoError(FactoryError):
    pass


def load_workflow(workflow):
    path = ROOT / "workflows" / f"{workflow}.json" if workflow in ("ltx", "wan") else Path(workflow)
    graph = json.loads(path.read_text())
    if not isinstance(graph, dict) or not graph or any(
        not isinstance(node, dict) or not isinstance(node.get("class_type"), str)
        or not isinstance(node.get("inputs"), dict) for node in graph.values()
    ):
        raise FactoryError("Нужен JSON воркфлоу в ComfyUI API format")
    tokens = [value for node in graph.values() for value in node["inputs"].values()]
    if any(token not in tokens for token in ("{{prompt}}", "{{seed}}", "{{prefix}}")):
        raise FactoryError("В графе нужны входы с маркерами {{prompt}}, {{seed}} и {{prefix}}")
    return graph


def graph_for(workflow, job):
    tokens = {
        "{{prompt}}": job["prompt"],
        "{{seed}}": int(job["request_id"].replace("-", "")[:13], 16),
        "{{prefix}}": f"darkrec/{job['project']}/{job['scene']}_{job['request_id']}",
    }
    graph = json.loads(workflow)
    for node in graph.values():
        for key, value in node["inputs"].items():
            if isinstance(value, str) and value in tokens:
                node["inputs"][key] = tokens[value]
    return graph


class Comfy:
    def __init__(self, base):
        url = urlsplit(base)
        if url.scheme != "http" or url.hostname not in ("127.0.0.1", "localhost", "::1") or url.username:
            raise FactoryError("Адрес ComfyUI должен указывать на локальный порт или SSH-туннель")
        self.base = base.rstrip("/")
        self.opener = build_opener(ProxyHandler({}))

    def request(self, route, payload=None):
        data = json.dumps(payload).encode() if payload is not None else None
        request = Request(self.base + route, data, headers={"Content-Type": "application/json"})
        return self.opener.open(request, timeout=10)

    def json(self, route, payload=None):
        try:
            with self.request(route, payload) as response:
                return json.load(response)
        except HTTPError as exc:
            with exc:
                if route == "/prompt" and exc.code in (400, 422):
                    details = exc.read(2000).decode(errors="replace")
                    raise VideoError(f"ComfyUI отклонил граф ({exc.code}). {details}") from exc
            raise Unavailable(f"ComfyUI HTTP {exc.code}") from exc
        except (URLError, OSError, ValueError, http.client.HTTPException) as exc:
            raise Unavailable(f"ComfyUI недоступен ({type(exc).__name__})") from exc

    def submit(self, job, graph):
        result = self.json("/prompt", {
            "prompt": graph, "prompt_id": job["request_id"], "client_id": job["request_id"],
        })
        if not isinstance(result, dict) or not isinstance(result.get("prompt_id"), str):
            raise Unavailable("ComfyUI не вернул ID задания")
        return result["prompt_id"]

    def preflight(self, workflow):
        definitions = self.json("/object_info")
        for node in json.loads(workflow).values():
            kind = node["class_type"]
            if kind not in definitions:
                raise FactoryError(f"В ComfyUI отсутствует узел {kind}")
            options = definitions[kind].get("input", {})
            required = options.get("required", {})
            available = {**required, **options.get("optional", {})}
            for key, value in node["inputs"].items():
                spec = available.get(key, [])
                if isinstance(value, str) and value.endswith(".safetensors") and spec:
                    choices = spec[0]
                    if isinstance(choices, list) and value not in choices:
                        raise FactoryError(f"В ComfyUI отсутствует модель {value} ({kind})")

    def inspect(self, job):
        known = job["remote_id"] or job["request_id"]
        item = self.json("/history/" + known).get(known)
        if item is not None:
            return known, item
        queue = self.json("/queue")
        for key in ("queue_running", "queue_pending"):
            for entry in queue.get(key, []):
                if entry[1] == known or entry[3].get("client_id") == job["request_id"]:
                    return entry[1], None
        if not job["remote_id"]:
            for remote, entry in self.json("/history?max_items=200").items():
                prompt = entry.get("prompt", [])
                if len(prompt) > 3 and prompt[3].get("client_id") == job["request_id"]:
                    return remote, entry
        return None, None

    def download(self, item, output, deadline):
        status = item.get("status", {}).get("status_str", "")
        if status != "success":
            messages = item.get("status", {}).get("messages", [])
            reason = next((msg[1].get("exception_message", "") for msg in messages
                           if msg[0] == "execution_error"), "")
            raise VideoError(("Ошибка генерации ComfyUI. " + reason)[:2000])
        videos = []
        for output_node in item.get("outputs", {}).values():
            for kind in ("videos", "gifs", "images"):
                for entry in output_node.get(kind, []):
                    if entry.get("type") == "output" and Path(entry.get("filename", "")).suffix.lower() == ".mp4":
                        videos.append(entry)
        if len(videos) != 1:
            raise VideoError(f"Ожидался один видеофайл, найдено {len(videos)}")
        video = videos[0]
        query = urlencode({key: video.get(key, "") for key in ("filename", "subfolder", "type")})
        output.parent.mkdir(parents=True, exist_ok=True)
        temporary = output.with_suffix(".partial")
        digest = hashlib.sha256()
        try:
            try:
                with self.request("/view?" + query) as response, temporary.open("wb") as file:
                    while True:
                        if time.time() >= deadline:
                            raise Unavailable("Истёк срок загрузки клипа")
                        chunk = response.read(1024 * 1024)
                        if not chunk:
                            break
                        file.write(chunk)
                        digest.update(chunk)
                    expected = response.headers.get("Content-Length")
                    if expected is not None and file.tell() != int(expected):
                        raise Unavailable("Видео загружено не полностью")
            except (URLError, OSError, http.client.HTTPException) as exc:
                raise Unavailable("Не удалось скачать видео из ComfyUI") from exc
            verify_video(temporary, timeout=max(1, min(120, deadline - time.time())))
            temporary.replace(output)
            return digest.hexdigest()
        finally:
            temporary.unlink(missing_ok=True)


def media_command(args, timeout=None, cwd=None):
    try:
        return subprocess.run(args, cwd=cwd, timeout=timeout, text=True, capture_output=True, check=True).stdout
    except subprocess.CalledProcessError as exc:
        raise VideoError(exc.stderr.strip()[-1800:] or f"Команда {args[0]} завершилась ошибкой") from exc
    except subprocess.TimeoutExpired as exc:
        raise VideoError(f"Команда {args[0]} превысила лимит времени") from exc


def probe(path):
    data = json.loads(media_command(
        ["ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", str(path)], timeout=15
    ))
    if not any(s.get("codec_type") == "video" and not s.get("disposition", {}).get("attached_pic")
               for s in data.get("streams", [])):
        raise VideoError("Файл не содержит видеодорожки")
    duration = float(data["format"].get("duration", 0))
    if not math.isfinite(duration) or duration <= 0:
        raise VideoError("Невозможно определить длительность видео")
    return data


def verify_video(path, timeout=120):
    probe(path)
    media_command(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-i", str(path),
                   "-map", "0:V:0", "-map", "0:a:0?", "-f", "null", "-"], timeout=timeout)


def simulate(output):
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix(".tmp.mp4")
    media_command(["ffmpeg", "-nostdin", "-y", "-v", "error", "-f", "lavfi", "-i",
                   "testsrc2=size=480x272:rate=24:duration=1", "-c:v", "libx264",
                   "-pix_fmt", "yuv420p", str(temporary)], timeout=30)
    verify_video(temporary)
    temporary.replace(output)
    return sha256(output)


def sha256(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def export(state, project, options):
    directory = state.project_dir(project)
    destination = directory / "output" / "assembly.mp4"
    jobs = state.jobs(project)
    if not jobs or any(job["status"] != "done" for job in jobs):
        raise FactoryError("Сборка доступна после завершения всех сцен")
    width, height, fps = (options[key] for key in ("width", "height", "fps"))
    pilot = options.get("pilot", False)
    if pilot and (len(jobs) != 8 or fps != 24):
        raise FactoryError("Минутный тест рассчитан на 8 сцен при 24 кадрах/с")
    if any(type(n) is not int or n <= 0 for n in (width, height, fps)) or width % 2 or height % 2:
        raise FactoryError("Для экспорта нужны чётные width и height и целый положительный fps")
    with tempfile.TemporaryDirectory(prefix="assembly-", dir=destination.parent) as temp:
        temp = Path(temp)
        filenames = []
        for index, job in enumerate(jobs):
            source = directory / job["path"]
            if sha256(source) != job["sha256"]:
                raise VideoError(f"Контрольная сумма изменилась у сцены {job['scene']}")
            data = probe(source)
            audio = any(s.get("codec_type") == "audio" for s in data["streams"])
            duration = float(data["format"]["duration"])
            if pilot:
                if duration < 7.5:
                    raise VideoError(f"Сцена {job['scene']} короче 7,5 секунды")
                filenames.append(str(source))
                continue
            target = f"{index:05d}.mp4"
            cmd = ["ffmpeg", "-nostdin", "-v", "error", "-i", str(source)]
            if not audio:
                cmd += ["-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"]
            cmd += ["-map", "0:V:0", "-map", "0:a:0" if audio else "1:a:0",
                    "-vf", f"scale={width}:{height}:force_original_aspect_ratio=decrease,"
                           f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2,setsar=1,fps={fps}",
                    "-af", "apad", "-t", f"{duration:.6f}", "-c:v", "libx264", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-ar", "48000", "-ac", "2", target]
            media_command(cmd, cwd=temp)
            filenames.append(target)
        if pilot:
            # Wan generates silent clips. Trim each on frame boundaries before joining.
            command = ["ffmpeg", "-nostdin", "-v", "error"]
            filters = []
            for i, filename in enumerate(filenames):
                command.extend(["-i", filename])
                filters.append(f"[{i}:v]fps=24,trim=end_frame=180,setpts=PTS-STARTPTS,"
                               f"scale={width}:{height}:force_original_aspect_ratio=increase,"
                               f"crop={width}:{height},setsar=1[v{i}]")
            filters.append("".join(f"[v{i}]" for i in range(8)) + "concat=n=8:v=1:a=0[out]")
            media_command(command + ["-filter_complex", ";".join(filters), "-map", "[out]",
                                     "-c:v", "libx264", "-crf", "17", "-pix_fmt", "yuv420p",
                                     "-movflags", "+faststart", "assembly.mp4"], cwd=temp)
            data = probe(temp / "assembly.mp4")
            video = next(s for s in data["streams"] if s["codec_type"] == "video")
            if int(video["nb_frames"]) != 1440 or abs(float(data["format"]["duration"]) - 60) > 0.001:
                raise VideoError("Проверка длительности минутного теста не пройдена")
        else:
            (temp / "shots.ffconcat").write_text("ffconcat version 1.0\n" +
                                                "".join(f"file {name}\n" for name in filenames))
            media_command(["ffmpeg", "-nostdin", "-v", "error", "-f", "concat", "-safe", "1",
                           "-i", "shots.ffconcat", "-map", "0", "-c", "copy", "-movflags", "+faststart",
                           "assembly.mp4"], cwd=temp)
        verify_video(temp / "assembly.mp4", timeout=None)
        shutil.move(temp / "assembly.mp4", destination)
    return destination
