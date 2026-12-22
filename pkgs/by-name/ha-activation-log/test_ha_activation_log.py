import asyncio
import datetime as dt
import json
import tempfile
import unittest
from pathlib import Path

import ha_activation_log as m
import websockets

SATELLITES = ["satellite-wohnzimmer", "satellite-arbeitszimmer"]
T0 = dt.datetime(2026, 12, 21, 9, 30, 0, 123000, tzinfo=dt.UTC)


def run_events(
    steps: list[tuple[str, float, dict | None]],
    satellite="assist_satellite.satellite_wohnzimmer",
) -> list[dict]:
    """Events shaped like HA 2026.12's pipeline debug data: type, data, ISO timestamp."""
    events = [
        {
            "type": kind,
            "data": data,
            "timestamp": (T0 + dt.timedelta(seconds=at)).isoformat(),
        }
        for kind, at, data in steps
    ]
    events.insert(
        0,
        {
            "type": "run-start",
            "data": {"satellite_id": satellite},
            "timestamp": T0.isoformat(),
        },
    )
    return events


def good_run(**kw) -> list[dict]:
    return run_events(
        [
            ("wake_word-start", 0.01, {}),
            ("wake_word-end", 0.5, {}),
            ("stt-start", 0.6, {}),
            ("stt-end", 1.5, {"stt_output": {"text": "wie spät ist es"}}),
            (
                "intent-end",
                1.75,
                {
                    "intent_output": {
                        "response": {
                            "speech": {"plain": {"speech": "Es ist halb zehn"}}
                        }
                    }
                },
            ),
            ("tts-end", 2.25, {"tts_output": {}}),
            ("run-end", 2.3, {}),
        ],
        **kw,
    )


class Fixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)
        self.words = m.WakeWords({"Computer (Wohnzimmer)": "computer_wohnzimmer"})
        self.hear("satellite-wohnzimmer", "Computer (Wohnzimmer)", -0.4)

    def hear(self, satellite: str, name: str, at: float) -> None:
        self.words.hear(
            {
                "event_type": m.WakeWords.EVENT,
                "data": {"wake_word": name, "satellite": satellite},
                "time_fired": (T0 + dt.timedelta(seconds=at)).isoformat(),
            }
        )

    def tearDown(self):
        self._tmp.cleanup()


class RunToEntry(Fixture):
    def test_normal_run(self):
        satellite, entry = m.run_to_entry(good_run(), SATELLITES, self.words)
        self.assertEqual(satellite, "satellite-wohnzimmer")
        self.assertEqual(
            entry,
            {
                "time": T0.isoformat(),
                "wake_word_id": "computer_wohnzimmer",
                "wake_word": "Computer (Wohnzimmer)",
                "score": None,
                "stt": "wie spät ist es",
                "reply": "Es ist halb zehn",
                "error": None,
                "duplicate": False,
                "duration_s": 2.25,
                "events": [
                    ["run-start", 0.0],
                    ["wake_word-start", 0.01],
                    ["wake_word-end", 0.5],
                    ["stt-start", 0.6],
                    ["stt-end", 1.5],
                    ["intent-end", 1.75],
                    ["tts-end", 2.25],
                    ["run-end", 2.3],
                ],
                "audio": None,
                "audio_start": None,
                "run_id": None,
                "source": "ha",
            },
        )

    def test_unknown_name_is_its_own_id(self):
        self.hear("satellite-wohnzimmer", "Hey Zimmer", -0.2)
        entry = m.run_to_entry(good_run(), SATELLITES, self.words)[1]
        self.assertEqual(entry["wake_word_id"], "Hey Zimmer")

    def wake_word_of(self, events):
        entry = m.run_to_entry(events, SATELLITES, self.words)[1]
        return entry["wake_word"], entry["wake_word_id"]

    def test_detection_outside_the_window_is_ignored(self):
        self.words = m.WakeWords({})
        self.hear("satellite-wohnzimmer", "Computer (Wohnzimmer)", -6)
        self.assertEqual(self.wake_word_of(good_run()), (None, None))
        self.hear("satellite-wohnzimmer", "Computer (Wohnzimmer)", 2)
        self.assertEqual(self.wake_word_of(good_run()), (None, None))

    def test_detection_of_another_satellite_is_ignored(self):
        self.words = m.WakeWords({})
        self.hear("satellite-arbeitszimmer", "Computer (Wohnzimmer)", -0.4)
        self.assertEqual(self.wake_word_of(good_run()), (None, None))

    def test_satellite_without_the_event_keeps_null(self):
        """The Pi's linux-voice-assistant fires no such event."""
        self.words = m.WakeWords({})
        self.assertEqual(self.wake_word_of(good_run()), (None, None))

    def test_latest_detection_before_the_run_wins(self):
        self.hear("satellite-wohnzimmer", "Hey Zimmer", -0.1)
        self.hear("satellite-wohnzimmer", "Computer (Wohnzimmer)", 30)
        self.assertEqual(self.wake_word_of(good_run()), ("Hey Zimmer", "Hey Zimmer"))

    def test_duplicate_wake_up_is_no_error(self):
        events = run_events(
            [
                ("wake_word-start", 0.01, {}),
                (
                    "error",
                    0.4,
                    {
                        "code": "duplicate_wake_up_detected",
                        "message": "Duplicate wake-up detected for Computer",
                    },
                ),
                ("run-end", 0.41, {}),
            ]
        )
        entry = m.run_to_entry(events, SATELLITES, self.words)[1]
        self.assertTrue(entry["duplicate"])
        self.assertIsNone(entry["error"])
        self.assertEqual(entry["duration_s"], 0.41)

    def test_duplicate_wake_up_hides_other_errors(self):
        events = run_events(
            [
                ("wake_word-start", 0.01, {}),
                ("error", 0.4, {"code": "duplicate_wake_up_detected"}),
                ("error", 0.5, {"code": "stt-no-text-recognized"}),
                ("run-end", 0.51, {}),
            ]
        )
        entry = m.run_to_entry(events, SATELLITES, self.words)[1]
        self.assertTrue(entry["duplicate"])
        self.assertIsNone(entry["error"])

    def test_stt_no_text(self):
        events = run_events(
            [
                ("wake_word-end", 0.5, {}),
                (
                    "error",
                    3.0,
                    {"code": "stt-no-text-recognized", "message": "No text recognized"},
                ),
                ("run-end", 3.01, {}),
            ]
        )
        entry = m.run_to_entry(events, SATELLITES, self.words)[1]
        self.assertEqual(entry["error"], "stt-no-text-recognized")
        self.assertFalse(entry["duplicate"])
        self.assertIsNone(entry["stt"])
        self.assertIsNone(entry["reply"])

    def test_other_satellite_is_skipped(self):
        events = good_run(satellite="assist_satellite.some_phone")
        self.assertIsNone(m.run_to_entry(events, SATELLITES, self.words))

    def test_unfinished_run_waits(self):
        self.assertIsNone(m.run_to_entry(good_run()[:-1], SATELLITES, self.words))


class StoreTest(Fixture):
    def test_run_written_once_even_after_restart(self):
        entry = m.run_to_entry(good_run(), SATELLITES, self.words)[1]
        store = m.Store(self.tmp / "log", 365)
        self.assertTrue(store.add("satellite-wohnzimmer", "r1", entry))
        self.assertFalse(store.add("satellite-wohnzimmer", "r1", entry))
        self.assertFalse(
            m.Store(self.tmp / "log", 365).add("satellite-wohnzimmer", "r1", entry)
        )
        lines = (
            (self.tmp / "log/satellite-wohnzimmer/activations.jsonl")
            .read_text()
            .splitlines()
        )
        self.assertEqual(len(lines), 1)
        self.assertEqual(json.loads(lines[0])["run_id"], "r1")

    def test_torn_last_line_gets_a_newline(self):
        path = self.tmp / "log/satellite-wohnzimmer/activations.jsonl"
        path.parent.mkdir(parents=True)
        path.write_text('{"run_id": "torn"')
        entry = m.run_to_entry(good_run(), SATELLITES, self.words)[1]
        m.Store(self.tmp / "log", 365).add("satellite-wohnzimmer", "r1", entry)
        lines = path.read_text().splitlines()
        self.assertEqual(len(lines), 2)
        self.assertEqual(json.loads(lines[1])["run_id"], "r1")

    def test_prune_drops_old_lines(self):
        store = m.Store(self.tmp / "log", 30)
        entry = m.run_to_entry(good_run(), SATELLITES, self.words)[1]
        store.add(
            "satellite-wohnzimmer",
            "old",
            {**entry, "time": (T0 - dt.timedelta(days=40)).isoformat()},
        )
        store.add("satellite-wohnzimmer", "new", entry)
        store.prune(T0)
        lines = (
            (self.tmp / "log/satellite-wohnzimmer/activations.jsonl")
            .read_text()
            .splitlines()
        )
        self.assertEqual([json.loads(line)["run_id"] for line in lines], ["new"])


class FakeHA:
    """Just enough of HA's websocket: auth, subscribe_events, and the three pipeline commands."""

    def __init__(self, runs: dict[str, list[dict]]):
        self.runs = runs

    async def handle(self, ws):
        await ws.send(json.dumps({"type": "auth_required"}))
        assert json.loads(await ws.recv())["access_token"] == "secret"
        await ws.send(json.dumps({"type": "auth_ok"}))
        async for raw in ws:
            msg = json.loads(raw)
            kind = msg["type"]
            if kind == "assist_pipeline/pipeline/list":
                result = {"pipelines": [{"id": "p1"}], "preferred_pipeline": "p1"}
            elif kind == "assist_pipeline/pipeline_debug/list":
                result = {
                    "pipeline_runs": [
                        {"pipeline_run_id": r, "timestamp": ""} for r in self.runs
                    ]
                }
            elif kind == "assist_pipeline/pipeline_debug/get":
                result = {"events": self.runs[msg["pipeline_run_id"]]}
            else:
                result = None
            await ws.send(
                json.dumps(
                    {
                        "id": msg["id"],
                        "type": "result",
                        "success": True,
                        "result": result,
                    }
                )
            )


class Websocket(Fixture):
    def test_collect(self):
        ha = FakeHA(
            {
                "r1": good_run(),
                "r2": good_run(satellite="assist_satellite.other"),
                "r3": good_run()[:-1],
            }
        )
        (self.tmp / "token").write_text("secret\n")

        async def go():
            async with websockets.serve(ha.handle, "127.0.0.1", 0) as server:
                port = server.sockets[0].getsockname()[1]
                client = await m.Client.connect(f"ws://127.0.0.1:{port}", "secret")
                reader = asyncio.create_task(client.reader())
                args = type("Args", (), {"satellite": SATELLITES})()
                store = m.Store(self.tmp / "log", 365)
                first = await m.collect(client, args, store, self.words)
                second = await m.collect(client, args, store, self.words)
                reader.cancel()
                await client.ws.close()
                return first, second, store

        first, second, store = asyncio.run(go())
        self.assertEqual((first, second), (1, 0))
        self.assertEqual(store.seen, {"r1", "r2"})

    def test_connection_dropped_mid_call_then_reconnect(self):
        ha = FakeHA({"r1": good_run()})
        connections = []

        async def handle(ws):
            connections.append(ws)
            if len(connections) == 1:
                await ws.send(json.dumps({"type": "auth_required"}))
                await ws.recv()
                await ws.send(json.dumps({"type": "auth_ok"}))
                await ws.recv()
                await ws.close()  # HA restarts while a call is pending
                return
            await ha.handle(ws)

        async def go():
            async with websockets.serve(handle, "127.0.0.1", 0) as server:
                url = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}"
                args = type("Args", (), {"satellite": SATELLITES})()
                store = m.Store(self.tmp / "log", 365)
                client = await m.Client.connect(url, "secret")
                reader = asyncio.create_task(client.reader())
                with self.assertRaises(ConnectionError):
                    await asyncio.wait_for(
                        m.collect(client, args, store, self.words), 5
                    )
                with self.assertRaises(ConnectionError):
                    await client.call(type="ping")
                await reader
                client = await m.Client.connect(url, "secret")
                reader = asyncio.create_task(client.reader())
                written = await m.collect(client, args, store, self.words)
                reader.cancel()
                await client.ws.close()
                return written

        self.assertEqual(asyncio.run(go()), 1)

    def test_malformed_run_is_skipped(self):
        bad = good_run()
        bad[0]["timestamp"] = "not a time"
        ha = FakeHA({"bad": bad, "r1": good_run()})

        async def go():
            async with websockets.serve(ha.handle, "127.0.0.1", 0) as server:
                url = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}"
                client = await m.Client.connect(url, "secret")
                reader = asyncio.create_task(client.reader())
                args = type("Args", (), {"satellite": SATELLITES})()
                store = m.Store(self.tmp / "log", 365)
                with self.assertLogs("ha-activation-log", "ERROR"):
                    written = await m.collect(client, args, store, self.words)
                reader.cancel()
                await client.ws.close()
                return written

        self.assertEqual(asyncio.run(go()), 1)


if __name__ == "__main__":
    unittest.main()
