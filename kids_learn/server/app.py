#!/usr/bin/env python3
"""小学习题宝后端中转服务（Python 3 标准库，无第三方依赖）。

职责：
1. /api/ocr      —— 夸克扫描王 Vision API 真实签名转发（clientSecret 不出服务端）
2. /api/similar  —— 基于母题调用真实 OpenAI 兼容大模型生成相似题（需配置凭据）
3. /api/health   —— 服务与配置状态

所有错误均返回真实原因，绝不返回模拟识别结果或伪造题目。
"""

from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

QUARK_ENDPOINT = "https://scan-business.quark.cn/vision"
QUARK_CONSOLE = "https://scan.quark.cn/business"

QUARK_ERROR_MESSAGES = {
    "00000": "成功",
    "A0100": "访问未授权：夸克 API Key 无效或已过期",
    "A0200": "请求参数有误",
    "A0201": "请求缺少必填参数",
    "A0202": "无效的时间戳，请校准设备时间",
    "A0203": "请求过期（时间戳有误）",
    "A0204": "重复请求",
    "A0205": "签名方法错误",
    "A0300": "超过 QPS 限制，请稍后重试",
    "A0301": "超过每日调用限制",
    "A0400": "图片解析失败",
    "A0401": "图片太大（夸克限制 ≤10MB）",
    "A0402": "图片太小",
    "A0403": "图片宽高比过大（夸克限制 <50）",
    "A0404": "图片格式错误",
    "A0405": "传入了多个图片",
    "A0406": "图片链接无法下载",
    "A0407": "图片链接存在安全风险",
    "A0408": "未识别到输入文件数据",
    "B0100": "夸克系统错误",
    "B0101": "夸克系统超时，请重试",
    "B0102": "夸克系统配置错误",
    "C0100": "第三方服务异常",
    "C0101": "文字识别服务异常",
}

MAX_IMAGE_BYTES = 10 * 1024 * 1024
MAX_SIMILAR_COUNT = 20


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str, **extra: Any):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.extra = extra

    def to_dict(self) -> dict[str, Any]:
        return {"code": self.code, "message": self.message, **self.extra}


def quark_signature(
    client_id: str,
    client_secret: str,
    sign_nonce: str,
    timestamp: str | int,
    business: str = "vision",
    sign_method: str = "SHA3-256",
) -> str:
    """按夸克官方文档生成 SHA3-256 小写十六进制签名。

    签名原文：{clientId}_vision_SHA3-256_{signNonce}_{timestamp}_{clientSecret}
    官方验证向量：
      client_id=test_id, secret=test_secret, nonce=091e00880df24ca0965f9416931b253c,
      timestamp=1694152918888
    """
    if sign_method.upper() not in ("SHA3-256", "SHA3_256"):
        raise ValueError("不支持的签名算法，仅支持 SHA3-256")
    raw = f"{client_id}_{business}_{sign_method}_{sign_nonce}_{timestamp}_{client_secret}"
    return hashlib.sha3_256(raw.encode("utf-8")).hexdigest().lower()


def build_quark_payload(
    image_base64: str | None = None,
    image_url: str | None = None,
    client_id: str = "",
    client_secret: str = "",
    function_option: str = "RecognizeGeneralDocument",
    service_option: str = "ocr",
    sign_method: str = "SHA3-256",
    timestamp: int | None = None,
    sign_nonce: str | None = None,
) -> dict[str, Any]:
    """构造夸克 Vision API 请求体。图片二选一：dataBase64 或 dataUrl。"""
    if not client_id or not client_secret:
        raise ApiError(
            401,
            "CREDENTIAL_REQUIRED",
            "缺少夸克扫描王 API Key。请到 https://scan.quark.cn/business 注册（赠送免费额度）获取 clientId 与 clientSecret。",
            docsUrl=QUARK_CONSOLE,
        )
    if bool(image_base64) == bool(image_url):
        raise ApiError(400, "INVALID_IMAGE", "必须且只能提供 imageBase64 或 imageUrl 之一")
    if image_base64:
        cleaned = re.sub(r"\s+", "", image_base64)
        if "," in cleaned and cleaned.startswith("data:"):
            cleaned = cleaned.split(",", 1)[1]
        try:
            raw_len = len(base64.b64decode(cleaned, validate=True))
        except Exception as exc:
            raise ApiError(400, "INVALID_BASE64", f"图片 base64 格式非法: {exc}") from exc
        if raw_len > MAX_IMAGE_BYTES:
            raise ApiError(400, "IMAGE_TOO_LARGE", "图片超过夸克 10MB 限制，请压缩后再试")
        if raw_len == 0:
            raise ApiError(400, "INVALID_IMAGE", "图片内容为空")
        data_field = {"dataBase64": cleaned}
    else:
        if not str(image_url).startswith(("http://", "https://")):
            raise ApiError(400, "INVALID_IMAGE_URL", "imageUrl 必须是 http(s) 地址")
        data_field = {"dataUrl": image_url}

    ts = timestamp if timestamp is not None else int(time.time() * 1000)
    nonce = sign_nonce or uuid.uuid4().hex
    signature = quark_signature(client_id, client_secret, nonce, ts, sign_method=sign_method)
    return {
        **data_field,
        "dataType": "image",
        "serviceOption": service_option,
        "inputConfigs": json.dumps({"function_option": function_option}, ensure_ascii=False),
        "reqId": uuid.uuid4().hex,
        "clientId": client_id,
        "signMethod": sign_method,
        "signNonce": nonce,
        "timestamp": ts,
        "signature": signature,
    }


def _find_key(obj: Any, key: str) -> Any:
    """在嵌套 dict/list 中查找第一个匹配的键（兼容夸克不同包装层级）。"""
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k.lower() == key.lower():
                return v
        for v in obj.values():
            found = _find_key(v, key)
            if found is not None:
                return found
    elif isinstance(obj, list):
        for item in obj:
            found = _find_key(item, key)
            if found is not None:
                return found
    return None


def parse_quark_response(body: dict[str, Any]) -> dict[str, Any]:
    """解析夸克 Vision API 响应，提取真实识别文本、公式与分段。"""
    code = str(_find_key(body, "code") or _find_key(body, "retCode") or "")
    if code and code != "00000":
        raise ApiError(
            502,
            code,
            QUARK_ERROR_MESSAGES.get(code, f"夸克 OCR 返回错误码 {code}"),
            raw=body,
        )
    ocr_info = _find_key(body, "OcrInfo")
    if ocr_info is None:
        # 无 code 且无 OcrInfo，视为无法解析的真实响应
        if code == "":
            raise ApiError(502, "UNEXPECTED_RESPONSE", "夸克返回了无法解析的响应结构", raw=body)
        ocr_info = []
    if isinstance(ocr_info, dict):
        ocr_info = [ocr_info]

    texts: list[str] = []
    formulas: list[str] = []
    regions: list[str] = []
    for entry in ocr_info:
        if not isinstance(entry, dict):
            continue
        text = entry.get("Text") or entry.get("text") or ""
        if text:
            texts.append(str(text))
        details = entry.get("Detail") or entry.get("detail") or []
        segment: list[str] = []
        for d in details if isinstance(details, list) else []:
            if not isinstance(d, dict):
                continue
            value = str(d.get("Value") or d.get("value") or "")
            dtype = str(d.get("Type") or d.get("type") or "")
            if not value:
                continue
            segment.append(value)
            if "Formula" in dtype:
                formulas.append(value)
        if segment:
            regions.append("".join(segment))
        elif text:
            regions.append(str(text))

    full_text = "\n".join(texts) if texts else "\n".join(regions)
    if not full_text.strip():
        raise ApiError(
            422,
            "EMPTY_OCR_RESULT",
            "夸克未识别到任何文字，请检查照片清晰度与拍摄角度",
            raw=body,
        )
    return {
        "code": "00000",
        "text": full_text,
        "latex": "\n".join(formulas),
        "regions": regions,
    }


def call_quark(payload: dict[str, Any], endpoint: str = QUARK_ENDPOINT, timeout: float = 20.0) -> dict[str, Any]:
    """真实 POST 夸克 Vision API。"""
    req = Request(
        endpoint,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urlopen(req, timeout=timeout) as resp:
            body = json.loads(resp.read().decode("utf-8"))
    except HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        raise ApiError(502, "QUARK_HTTP_ERROR", f"夸克服务 HTTP {exc.code}: {detail[:300]}") from exc
    except URLError as exc:
        raise ApiError(502, "QUARK_UNREACHABLE", f"无法连接夸克 OCR 服务: {exc.reason}") from exc
    except (ValueError, TimeoutError) as exc:
        raise ApiError(502, "QUARK_BAD_RESPONSE", f"夸克响应解析失败: {exc}") from exc
    return parse_quark_response(body)


def _extract_json(text: str) -> dict[str, Any] | list[Any]:
    """从大模型可能带 Markdown 代码块的回复中提取 JSON。"""
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re.sub(r"^```[a-zA-Z]*\s*", "", cleaned)
        cleaned = re.sub(r"\s*```$", "", cleaned)
    start = min([i for i in (cleaned.find("{"), cleaned.find("[")) if i >= 0], default=-1)
    if start < 0:
        raise ValueError("模型未返回 JSON 结构")
    return json.loads(cleaned[start:])


def generate_similar_via_llm(
    stem: str,
    count: int,
    api_key: str,
    endpoint: str,
    model: str,
    subject: str = "数学",
    kp_tags: list[str] | None = None,
) -> list[dict[str, str]]:
    """调用真实 OpenAI 兼容 /chat/completions 生成相似题。

    参数与凭据必须由调用方提供或来自环境变量，不得硬编码占位值。
    """
    if not api_key or not endpoint or not model:
        raise ApiError(
            422,
            "SIMILAR_PROVIDER_NOT_CONFIGURED",
            "相似题生成服务未配置。可直接使用 App 内置数学变式引擎，"
            "或设置 SIMILAR_LLM_ENDPOINT / SIMILAR_LLM_API_KEY / SIMILAR_LLM_MODEL 启用全学科生成。",
        )
    if count < 1 or count > MAX_SIMILAR_COUNT:
        raise ApiError(400, "INVALID_COUNT", f"生成数量须为 1..{MAX_SIMILAR_COUNT}")
    if not stem.strip():
        raise ApiError(400, "EMPTY_STEM", "母题题干不能为空")

    tags = "、".join(kp_tags or [])
    prompt = (
        "你是一位中小学命题老师。请严格依据母题的知识点、难度与题型，"
        f"生成 {count} 道互不相同的相似题（不要与母题重复）。\n"
        f"学科：{subject}\n知识点：{tags or '由母题推断'}\n母题：{stem}\n"
        '仅返回 JSON 数组，每个元素含 stem、answer、analysis 三个字符串字段，不要输出任何其他文字。'
    )
    payload = {
        "model": model,
        "messages": [
            {"role": "system", "content": "你是严谨的学科命题与解题助手，只输出合法 JSON。"},
            {"role": "user", "content": prompt},
        ],
        "temperature": 0.8,
    }
    req = Request(
        endpoint,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {api_key}"},
        method="POST",
    )
    try:
        with urlopen(req, timeout=30.0) as resp:
            body = json.loads(resp.read().decode("utf-8"))
    except HTTPError as exc:
        raise ApiError(502, "LLM_HTTP_ERROR", f"相似题服务 HTTP {exc.code}") from exc
    except URLError as exc:
        raise ApiError(502, "LLM_UNREACHABLE", f"无法连接相似题服务: {exc.reason}") from exc

    try:
        content = body["choices"][0]["message"]["content"]
        parsed = _extract_json(content)
    except (KeyError, IndexError, ValueError, json.JSONDecodeError) as exc:
        raise ApiError(502, "LLM_BAD_RESPONSE", f"相似题服务返回内容无法解析: {exc}") from exc

    if isinstance(parsed, dict):
        parsed = parsed.get("items") or parsed.get("questions") or [parsed]
    if not isinstance(parsed, list):
        raise ApiError(502, "LLM_BAD_RESPONSE", "相似题服务返回的题目列表格式不正确")

    items: list[dict[str, str]] = []
    seen = {stem.strip()}
    for raw in parsed:
        if not isinstance(raw, dict):
            continue
        q_stem = str(raw.get("stem") or "").strip()
        if not q_stem or q_stem in seen:
            continue
        seen.add(q_stem)
        items.append({
            "stem": q_stem,
            "answer": str(raw.get("answer") or "").strip(),
            "analysis": str(raw.get("analysis") or "").strip(),
            "source": "llm_similar",
        })
        if len(items) >= count:
            break
    if not items:
        raise ApiError(422, "EMPTY_SIMILAR_RESULT", "相似题服务未返回有效题目")
    return items


class Handler(BaseHTTPRequestHandler):
    def log_message(self, format: str, *args: Any) -> None:
        pass

    def _send(self, status: int, body: dict[str, Any]) -> None:
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _read_json(self) -> dict[str, Any]:
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError as exc:
            raise ApiError(400, "INVALID_LENGTH", "Content-Length 非法") from exc
        if length <= 0 or length > 16 * 1024 * 1024:
            raise ApiError(400, "INVALID_BODY_SIZE", "请求体为空或超过 16MB 限制")
        raw = self.rfile.read(length)
        try:
            obj = json.loads(raw.decode("utf-8"))
        except (ValueError, UnicodeDecodeError) as exc:
            raise ApiError(400, "INVALID_JSON", f"请求体不是合法 JSON: {exc}") from exc
        if not isinstance(obj, dict):
            raise ApiError(400, "INVALID_JSON", "请求体必须是 JSON 对象")
        return obj

    def do_GET(self) -> None:
        path = self.path.split("?", 1)[0]
        if path == "/api/health":
            self._send(200, {
                "status": "ok",
                "quarkEndpoint": QUARK_ENDPOINT,
                "quarkCredentialConfigured": bool(
                    os.environ.get("QUARK_CLIENT_ID") and os.environ.get("QUARK_CLIENT_SECRET")
                ),
                "similarLlmConfigured": bool(
                    os.environ.get("SIMILAR_LLM_ENDPOINT")
                    and os.environ.get("SIMILAR_LLM_API_KEY")
                    and os.environ.get("SIMILAR_LLM_MODEL")
                ),
            })
            return
        self._send(404, {"code": "NOT_FOUND", "message": f"未知接口 {path}"})

    def do_POST(self) -> None:
        path = self.path.split("?", 1)[0]
        try:
            data = self._read_json()
            if path == "/api/ocr":
                client_id = data.get("clientId") or os.environ.get("QUARK_CLIENT_ID", "")
                client_secret = data.get("clientSecret") or os.environ.get("QUARK_CLIENT_SECRET", "")
                payload = build_quark_payload(
                    image_base64=data.get("imageBase64"),
                    image_url=data.get("imageUrl"),
                    client_id=str(client_id),
                    client_secret=str(client_secret),
                    function_option=str(data.get("functionOption") or "RecognizeGeneralDocument"),
                )
                self._send(200, call_quark(payload, str(data.get("endpoint") or QUARK_ENDPOINT)))
                return
            if path == "/api/similar":
                items = generate_similar_via_llm(
                    stem=str(data.get("stem") or ""),
                    count=int(data.get("count") or 0),
                    api_key=str(data.get("apiKey") or os.environ.get("SIMILAR_LLM_API_KEY", "")),
                    endpoint=str(data.get("endpoint") or os.environ.get("SIMILAR_LLM_ENDPOINT", "")),
                    model=str(data.get("model") or os.environ.get("SIMILAR_LLM_MODEL", "")),
                    subject=str(data.get("subject") or "数学"),
                    kp_tags=data.get("kpTags") if isinstance(data.get("kpTags"), list) else [],
                )
                self._send(200, {"code": "00000", "count": len(items), "items": items})
                return
            self._send(404, {"code": "NOT_FOUND", "message": f"未知接口 {path}"})
        except ApiError as err:
            self._send(err.status, err.to_dict())
        except (TypeError, ValueError) as err:
            self._send(400, {"code": "INVALID_PARAMETER", "message": str(err)})
        except Exception as err:  # noqa: BLE001
            self._send(500, {"code": "INTERNAL_ERROR", "message": f"服务内部错误: {err}"})


def main() -> None:
    port = int(os.environ.get("PORT", "8080"))
    server = ThreadingHTTPServer(("0.0.0.0", port), Handler)
    print(f"kids_learn backend listening on :{port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
