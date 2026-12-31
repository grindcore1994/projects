import json
import os
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from factory_agent import plan
from factory_media import Comfy, Unavailable, VideoError, export, probe, sha256, verify_video
from factory_state import FactoryError, ROOT, State, config
from factory_vast import cleanup, create
from factory_worker import work


class FactoryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        env = patch.dict(os.environ, {"FACTORY_HOME": temporary.name})
        env.start()
        self.addCleanup(env.stop)
        self.state = State()
        self.addCleanup(self.state.db.close)
        self.settings = config()
        self.settings["export"].update(width=480, height=272)
        self.settings["comfy"]["job_timeout_seconds"] = 2
        folder = self.state.project_dir("test")
        folder.mkdir(parents=True)
        (folder / "storyboard.json").write_text((ROOT / "examples/storyboard.json").read_text())

    def test_pause_resume_and_handoff_preserve_output(self):
        self.state.start("test", "ltx", "mock")
        self.state.set_project("test", "paused")
        work(self.state, "test", self.settings, False, None)
        self.assertEqual(self.state.status("test")["scenes"]["queued"], 2)

        self.state.set_project("test", "active")
        first = self.state.claim("test", "mock")
        self.state.set_agent("claude")
        self.state.start("test", "ltx", "mock")
        work(self.state, "test", self.settings, False, None)
        jobs = self.state.jobs("test")
        self.assertEqual([job["attempts"] for job in jobs], [1, 1])
        self.assertEqual(jobs[0]["request_id"], first["request_id"])
        self.assertEqual(self.state.status("test")["agent"], "claude")
        output = export(self.state, "test", self.settings["export"])
        verify_video(output)
        for job in jobs:
            self.assertEqual(sha256(self.state.project_dir("test") / job["path"]), job["sha256"])

    def test_pilot_has_exactly_1440_frames(self):
        folder = self.state.project_dir("minute")
        (folder / "output").mkdir(parents=True)
        scenes = [{"id": str(i), "prompt": "test"} for i in range(8)]
        (folder / "storyboard.json").write_text(json.dumps({"scenes": scenes}))
        self.state.start("minute", "wan", "mock")
        clip = folder / "test.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "color=blue:size=320x192:rate=24",
                        "-frames:v", "193", str(clip)], check=True)
        for job in self.state.jobs("minute"):
            self.state.update_job(job, status="done", path="test.mp4", sha256=sha256(clip))
        movie = export(self.state, "minute", dict(config()["export"], pilot=True))
        data = probe(movie)
        self.assertEqual(int(data["streams"][0]["nb_frames"]), 1440)
        self.assertEqual(float(data["format"]["duration"]), 60)

    def test_agent_fallback(self):
        source = self.state.home / "script.txt"
        source.write_text("A train approaches a seaside station.")
        expected = {"scenes": [{"id": "arrival", "prompt": "A train approaches the station."}]}
        with patch("factory_agent.ask", side_effect=[subprocess.CalledProcessError(1, ["codex"]), expected]) as ask:
            result = plan(self.state, "agent-test", source, self.settings["agent"], 1)
        self.assertEqual([call.args[0] for call in ask.call_args_list], ["codex", "claude"])
        self.assertEqual(result["agent"], "claude")
        self.assertEqual(json.loads((self.state.project_dir("agent-test") / "storyboard.json").read_text()), expected)

    def test_worker_lock_is_exclusive(self):
        with self.state.lock("worker"):
            with self.assertRaises(FactoryError), self.state.lock("worker"):
                self.fail("Concurrent worker obtained the lock")

    def test_lost_comfy_response_is_reconciled_without_second_post(self):
        self.state.start("test", "wan", "comfy")
        requests = []
        rejected = []

        def api(comfy, route, payload=None):
            if route == "/system_stats":
                return {}
            if route == "/object_info":
                workflow = json.loads(self.state.project("test")["workflow"])
                return {node["class_type"]: {} for node in workflow.values()}
            if route == "/prompt":
                requests.append(payload)
                if len(requests) == 1:
                    raise Unavailable("Lost response after accepting the job")
                return {"prompt_id": payload["prompt_id"]}
            if route.startswith("/history/"):
                request_id = route.rsplit("/", 1)[1]
                return {request_id: {}}
            self.fail(f"Unexpected Comfy route {route}")

        def download(comfy, item, output, deadline):
            if output.stem == "lighthouse-door-01":
                rejected.append(output.stem)
                raise VideoError("Test failure")
            from factory_media import simulate
            return simulate(output)

        with patch.object(Comfy, "json", api), patch.object(Comfy, "download", download):
            work(self.state, "test", self.settings, False, None)
        jobs = self.state.jobs("test")
        self.assertEqual(len(requests), 2)
        self.assertEqual([job["status"] for job in jobs], ["done", "failed"])
        self.assertEqual(rejected, ["lighthouse-door-01"])
        self.assertEqual(self.state.retry_failed("test", 0), 0)
        self.assertEqual(self.state.retry_failed("test", 3), 1)
        self.assertEqual([job["status"] for job in self.state.jobs("test")], ["done", "queued"])

    def test_ambiguous_vast_create_keeps_budget_reserved_until_verified(self):
        self.state.start("test", "wan", "vast")
        options = self.settings["vast"]
        options["image"] = "mock/comfy:fixture"
        choices = [{"id": 42, "usd_per_hour": 0.6}]
        with patch("factory_vast.offers", return_value=choices), patch("factory_vast.cli",
                                                                      side_effect=FactoryError("timeout")):
            with self.assertRaisesRegex(FactoryError, "timeout"):
                create(self.state, "test", options, self.settings["budget"], 42)
        self.assertIsNotNone(self.state.open_lease())
        with patch("factory_vast.instances", return_value=[]):
            with self.assertRaisesRegex(FactoryError, "Неизвестен"):
                cleanup(self.state)
            self.assertTrue(cleanup(self.state, assume_missing=True))
        self.assertIsNone(self.state.open_lease())
        self.settings["budget"]["project_usd"] = 0.9
        with patch("factory_vast.offers", return_value=choices), patch("factory_vast.cli") as cli:
            with self.assertRaisesRegex(FactoryError, "Лимит резерва"):
                create(self.state, "test", options, self.settings["budget"], 42)
            cli.assert_not_called()

    def test_vast_is_destroyed_when_bootstrap_fails(self):
        self.state.start("test", "wan", "vast")
        self.settings["vast"]["image"] = "mock/comfy:fixture"
        choices = [{"id": 42, "usd_per_hour": 0.6}]
        with patch("factory_vast.offers", return_value=choices), \
             patch("factory_vast.cli", side_effect=[{"success": True, "new_contract": 7}, {"success": True}]) as cli, \
             patch("factory_vast.tunnel", side_effect=FactoryError("Cannot connect")), \
             patch("factory_vast.instances", side_effect=[[{"id": 7}], []]):
            with self.assertRaisesRegex(FactoryError, "явный флаг"):
                work(self.state, "test", self.settings, False, None)
            cli.assert_not_called()
            with self.assertRaisesRegex(FactoryError, "Cannot connect"):
                work(self.state, "test", self.settings, True, None)
        self.assertEqual(cli.call_args_list[-1].args, ("destroy", "instance", 7, "-y"))
        self.assertIsNone(self.state.open_lease())
        self.assertEqual(self.state.status("test")["scenes"]["queued"], 2)


if __name__ == "__main__":
    unittest.main()
