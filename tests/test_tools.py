import http.server
import itertools
import json
import pathlib
import shutil
import subprocess
import sys
import threading
import time
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tools"))
import image_list
import loadgen
import sizing


class Sizing(unittest.TestCase):
    base = dict(**sizing.MODELS["qwen2.5-7b"], gpu_gib=79.0, rps=5, input_tokens=1500, output_tokens=300)

    def test_kv_bytes_per_token_by_hand(self):
        # 2 vectors x 28 layers x 4 heads x 128 wide x 2 bytes
        self.assertEqual(sizing.kv_bytes_per_token(28, 4, 128), 57344)

    def test_hand_worked_example(self):
        r = sizing.size(**self.base, tps=900)
        self.assertAlmostEqual(r["weights_gib"], 14.2, delta=0.1)
        self.assertAlmostEqual(r["kv_cache_gib"], 79 * .9 - 1.5 - 14.2, delta=0.2)
        self.assertEqual(r["in_flight"], 50.0)                    # 5 rps x (1 + 300 x 0.03) s
        self.assertEqual(r["replicas_for_throughput"], 3)         # 1500 tok/s x 1.3 / 900
        self.assertEqual((r["replicas"], r["limited_by"]), (4, "throughput"))

    def test_long_context_becomes_memory_bound(self):
        r = sizing.size(**{**self.base, "input_tokens": 60000}, tps=5000)
        self.assertEqual(r["limited_by"], "memory")

    def test_model_that_does_not_fit(self):
        r = sizing.size(**sizing.MODELS["llama-3.3-70b"], gpu_gib=79.0, rps=1, input_tokens=100, output_tokens=100)
        self.assertFalse(r["fits"])

    def test_70b_fits_on_four_gpus(self):
        r = sizing.size(**sizing.MODELS["llama-3.3-70b"], gpu_gib=79.0, gpus_per_replica=4, rps=1,
                        input_tokens=100, output_tokens=100)
        self.assertTrue(r["fits"])

    def test_cost(self):
        r = sizing.size(**self.base, tps=900, node_hour=4.775)
        self.assertEqual(r["cost_per_month"], round(4 * 4.775 * 730))


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if body["model"] == "missing":
            self.send_response(404)
            self.end_headers()
            self.wfile.write(b'{"error":"no such model"}')
            return
        self.send_response(200)
        self.end_headers()
        time.sleep(0.05)
        for _ in range(body["max_tokens"]):
            self.wfile.write(b'data: {"choices":[{"delta":{"content":"x"}}]}\n\n')
            self.wfile.flush()
            time.sleep(0.01)
        if body["model"] != "cut":
            self.wfile.write(b"data: [DONE]\n\n")


class LoadGen(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()
        cls.url = f"http://127.0.0.1:{cls.server.server_port}"

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()

    def test_measures_stream(self):
        r = loadgen.run(self.url, "m", 4, 8, "hi", 5)
        self.assertEqual((r["ok"], r["errors"]), (8, {}))
        self.assertGreaterEqual(r["ttft_ms"]["p50"], 45)
        self.assertGreaterEqual(r["itl_ms"]["p50"], 8)
        self.assertGreater(r["output_tokens_per_second"], 0)

    def test_reports_http_errors(self):
        r = loadgen.run(self.url, "missing", 1, 2, "hi", 5)
        self.assertEqual(r["ok"], 0)
        self.assertTrue(next(iter(r["errors"])).startswith("404"))

    def test_detects_truncated_stream(self):
        r = loadgen.run(self.url, "cut", 1, 1, "hi", 3)
        self.assertEqual(r["ok"], 0)
        self.assertIn("before [DONE]", next(iter(r["errors"])))

    def test_percentile_is_nearest_rank(self):
        self.assertEqual(loadgen.percentile(list(range(1, 101)), 95), 95)
        self.assertEqual(loadgen.percentile([7], 99), 7)


class ImageList(unittest.TestCase):
    def test_plain_and_short_names(self):
        got = image_list.extract('      - image: quay.io/a/b:v1\n        image: "busybox:1.37"\n   image: kserve/agent:v1\n')
        self.assertEqual(got, {"quay.io/a/b:v1", "docker.io/library/busybox:1.37", "docker.io/kserve/agent:v1"})

    def test_operator_triplet(self):
        got = image_list.extract("  toolkit:\n    enabled: true\n    repository: nvcr.io/nvidia/k8s\n    image: container-toolkit\n"
                                 "    version: v1.2\n  gfd:\n    repository: nvcr.io/nvidia\n    image: k8s-device-plugin\n    version: v3\n")
        self.assertEqual(got, {"nvcr.io/nvidia/k8s/container-toolkit:v1.2", "nvcr.io/nvidia/k8s-device-plugin:v3"})

    def test_image_in_operator_argument(self):
        got = image_list.extract("  - --prometheus-config-reloader=quay.io/p/reloader:v0.96.0\n")
        self.assertEqual(got, {"quay.io/p/reloader:v0.96.0"})

    def test_collisions(self):
        self.assertEqual(image_list.collisions({"a.io/x/y:1", "b.io/x/y:1", "b.io/z:1"}), [["a.io/x/y:1", "b.io/x/y:1"]])


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class CalculatorOnThePage(unittest.TestCase):
    def test_same_answers_as_sizing_py(self):
        cases = [dict(model=m, gpu=g, rps=r, input_tokens=i, output_tokens=o, tps=t, spares=1, node_hour=4.775)
                 for m, g, r, i, o, t in itertools.product(
                     sizing.MODELS, sizing.GPUS, (0.5, 5, 40), (200, 1500, 30000), (50, 300), (120, 900))]
        script = ("import {size,MODELS,GPUS} from './tools/sizing.mjs';let s='';for await(const c of process.stdin)s+=c;"
                  "console.log(JSON.stringify(JSON.parse(s).map(c=>size({...c,...MODELS[c.model],gpu_gib:GPUS[c.gpu]}))))")
        p = subprocess.run(["node", "--input-type=module", "-e", script], input=json.dumps(cases), text=True,
                           capture_output=True, check=True, cwd=pathlib.Path(__file__).resolve().parent.parent)
        for case, js in zip(cases, json.loads(p.stdout), strict=True):
            args = {k: v for k, v in case.items() if k not in ("model", "gpu")}
            py = sizing.size(**sizing.MODELS[case["model"]], gpu_gib=sizing.GPUS[case["gpu"]], **args)
            for key in js.keys() - {"reason"}:
                self.assertAlmostEqual(js[key], py[key], delta=0.11 if key.endswith("gib") else 1, msg=f"{key} {case}") \
                    if isinstance(js[key], (int, float)) and not isinstance(js[key], bool) else self.assertEqual(js[key], py[key], case)


if __name__ == "__main__":
    unittest.main()
