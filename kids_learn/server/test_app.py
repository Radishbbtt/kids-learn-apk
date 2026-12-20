#!/usr/bin/env python3
"""后端接口单元测试：python3 -m unittest discover -s server -p 'test_*.py' -v"""
import base64
import hashlib
import json
import os
import sys
import threading
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.request import Request, urlopen

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import app  # noqa: E402


class QuarkSignatureTest(unittest.TestCase):
    def test_signature_matches_sha3_256(self):
        cid, secret, nonce, ts = "test_id", "test_secret", "091e00880df24ca0965f9416931b253c", 1694152918888
        raw = f"{cid}_vision_SHA3-256_{nonce}_{ts}_{secret}"
        expected = hashlib.sha3_256(raw.encode("utf-8")).hexdigest().lower()
        self.assertEqual(app.quark_signature(cid, secret, nonce, ts), expected)
        self.assertEqual(len(expected), 64)
        self.assertEqual(expected, expected.lower())

    def test_signature_changes_with_inputs(self):
        base = app.quark_signature("id", "secret", "nonce1", 123)
        self.assertNotEqual(base, app.quark_signature("id", "secret", "nonce2", 123))
        self.assertNotEqual(base, app.quark_signature("id", "secret2", "nonce1", 123))
        self.assertNotEqual(base, app.quark_signature("id", "secret", "nonce1", 124))
        with self.assertRaises(ValueError):
            app.quark_signature("id", "secret", "n", 1, sign_method="MD5")


class BuildPayloadTest(unittest.TestCase):
    IMG_B64 = base64.b64encode(b"\x89PNG\r\n\x1a\nfake-image-bytes").decode("ascii")

    def test_requires_credentials(self):
        with self.assertRaises(app.ApiError) as ctx:
            app.build_quark_payload(image_base64=self.IMG_B64, client_id="", client_secret="")
        self.assertEqual(ctx.exception.status, 401)
        self.assertEqual(ctx.exception.code, "CREDENTIAL_REQUIRED")
        self.assertIn("scan.quark.cn/business", ctx.exception.message)

    def test_builds_real_quark_request(self):
        p = app.build_quark_payload(
            image_base64=self.IMG_B64, client_id="cid", client_secret="csecret",
            timestamp=1700000000000, sign_nonce="fixednonce",
        )
        self.assertEqual(p["dataBase64"], self.IMG_B64)
        self.assertEqual(p["dataType"], "image")
        self.assertEqual(p["serviceOption"], "ocr")
        self.assertEqual(json.loads(p["inputConfigs"])["function_option"], "RecognizeGeneralDocument")
        self.assertEqual(p["signMethod"], "SHA3-256")
        self.assertEqual(p["clientId"], "cid")
        self.assertEqual(p["timestamp"], 1700000000000)
        self.assertEqual(p["signature"], app.quark_signature("cid", "csecret", "fixednonce", 1700000000000))
        self.assertTrue(p["reqId"])

    def test_image_validation(self):
        with self.assertRaises(app.ApiError):
            app.build_quark_payload(client_id="a", client_secret="b")
        with self.assertRaises(app.ApiError) as ctx:
            app.build_quark_payload(image_base64="!!!not-base64!!!", client_id="a", client_secret="b")
        self.assertEqual(ctx.exception.code, "INVALID_BASE64")
        with self.assertRaises(app.ApiError) as ctx:
            app.build_quark_payload(image_url="ftp://bad", client_id="a", client_secret="b")
        self.assertEqual(ctx.exception.code, "INVALID_IMAGE_URL")
        p = app.build_quark_payload(image_url="https://example.com/a.jpg", client_id="a", client_secret="b")
        self.assertEqual(p["dataUrl"], "https://example.com/a.jpg")
        self.assertNotIn("dataBase64", p)


class ParseQuarkResponseTest(unittest.TestCase):
    SAMPLE = {
        "OcrInfo": [{
            "Text": "解方程：x² + 2x − 3 = 0",
            "Detail": [
                {"Type": "PrintedText", "Value": "解方程："},
                {"Type": "PrintedFormula", "Value": "x² + 2x − 3 = 0"},
            ],
        }]
    }

    def test_parses_documented_shape(self):
        r = app.parse_quark_response(self.SAMPLE)
        self.assertEqual(r["code"], "00000")
        self.assertEqual(r["text"], "解方程：x² + 2x − 3 = 0")
        self.assertEqual(r["latex"], "x² + 2x − 3 = 0")
        self.assertEqual(r["regions"], ["解方程：x² + 2x − 3 = 0"])

    def test_parses_wrapped_shape(self):
        r = app.parse_quark_response({"code": "00000", "data": self.SAMPLE})
        self.assertIn("2x", r["text"])

    def test_maps_auth_error(self):
        with self.assertRaises(app.ApiError) as ctx:
            app.parse_quark_response({"code": "A0100"})
        self.assertEqual(ctx.exception.code, "A0100")
        self.assertIn("未授权", ctx.exception.message)

    def test_rejects_empty_and_unknown(self):
        with self.assertRaises(app.ApiError) as ctx:
            app.parse_quark_response({"code": "00000", "OcrInfo": [{"Text": ""}]})
        self.assertEqual(ctx.exception.code, "EMPTY_OCR_RESULT")
        with self.assertRaises(app.ApiError) as ctx:
            app.parse_quark_response({"unexpected": 1})
        self.assertEqual(ctx.exception.code, "UNEXPECTED_RESPONSE")


class SimilarProviderTest(unittest.TestCase):
    def test_requires_configuration(self):
        with self.assertRaises(app.ApiError) as ctx:
            app.generate_similar_via_llm("x+1=2", 3, "", "", "")
        self.assertEqual(ctx.exception.code, "SIMILAR_PROVIDER_NOT_CONFIGURED")
        self.assertEqual(ctx.exception.status, 422)

    def test_validates_count_and_stem(self):
        for bad in (0, -1, 21):
            with self.assertRaises(app.ApiError) as ctx:
                app.generate_similar_via_llm("x+1=2", bad, "k", "https://api.example.com/v1", "m")
            self.assertEqual(ctx.exception.code, "INVALID_COUNT")
        with self.assertRaises(app.ApiError) as ctx:
            app.generate_similar_via_llm("  ", 2, "k", "https://api.example.com/v1", "m")
        self.assertEqual(ctx.exception.code, "EMPTY_STEM")

    def test_extract_json_from_markdown(self):
        parsed = app._extract_json('```json\n[{"stem":"2x=4","answer":"x=2","analysis":""}] \n```')
        self.assertEqual(parsed[0]["answer"], "x=2")


class HttpApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = app.ThreadingHTTPServer(("127.0.0.1", 0), app.Handler)
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()

    def _post(self, path, data):
        req = Request(
            f"http://127.0.0.1:{self.port}{path}",
            data=json.dumps(data).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urlopen(req, timeout=5) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except HTTPError as exc:
            return exc.code, json.loads(exc.read().decode("utf-8"))

    def test_health(self):
        with urlopen(f"http://127.0.0.1:{self.port}/api/health", timeout=5) as resp:
            body = json.loads(resp.read().decode("utf-8"))
        self.assertEqual(body["status"], "ok")
        self.assertEqual(body["quarkEndpoint"], "https://scan-business.quark.cn/vision")

    def test_ocr_missing_credentials_returns_real_blocker(self):
        # 确保环境变量不干扰
        with patch.dict(os.environ, {"QUARK_CLIENT_ID": "", "QUARK_CLIENT_SECRET": ""}):
            status, body = self._post("/api/ocr", {"imageBase64": base64.b64encode(b"x").decode()})
        self.assertEqual(status, 401)
        self.assertEqual(body["code"], "CREDENTIAL_REQUIRED")
        self.assertIn("scan.quark.cn/business", body["message"])

    def test_ocr_success_with_mocked_network(self):
        def fake_urlopen(req, timeout=20.0):
            payload = json.loads(req.data.decode("utf-8"))
            self.assertEqual(payload["signature"], app.quark_signature(
                "cid", "secret", payload["signNonce"], payload["timestamp"]))
            class FakeResp:
                def __enter__(self): return self
                def __exit__(self, *a): return False
                def read(self): return json.dumps(app.ParseQuarkResponseTest.SAMPLE).encode("utf-8")
            return FakeResp()

        with patch.object(app, "urlopen", side_effect=fake_urlopen):
            status, body = self._post("/api/ocr", {
                "imageBase64": base64.b64encode(b"fake-image").decode(),
                "clientId": "cid", "clientSecret": "secret",
            })
        self.assertEqual(status, 200)
        self.assertEqual(body["code"], "00000")
        self.assertEqual(body["text"], "解方程：x² + 2x − 3 = 0")

    def test_similar_not_configured(self):
        with patch.dict(os.environ, {"SIMILAR_LLM_API_KEY": "", "SIMILAR_LLM_ENDPOINT": "", "SIMILAR_LLM_MODEL": ""}):
            status, body = self._post("/api/similar", {"stem": "x+1=2", "count": 3})
        self.assertEqual(status, 422)
        self.assertEqual(body["code"], "SIMILAR_PROVIDER_NOT_CONFIGURED")

    def test_not_found_and_bad_json(self):
        status, body = self._post("/api/unknown", {})
        self.assertEqual(status, 404)
        req = Request(
            f"http://127.0.0.1:{self.port}/api/ocr", data=b"{bad",
            headers={"Content-Type": "application/json"}, method="POST",
        )
        with self.assertRaises(HTTPError) as ctx:
            urlopen(req, timeout=5)
        self.assertEqual(ctx.exception.code, 400)
        self.assertEqual(json.loads(ctx.exception.read().decode())["code"], "INVALID_JSON")


if __name__ == "__main__":
    unittest.main(verbosity=2)
