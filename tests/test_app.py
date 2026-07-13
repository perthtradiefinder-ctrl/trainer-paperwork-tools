import hashlib
import hmac
import io
import json

import pytest
from openpyxl import load_workbook

import app as bot


@pytest.fixture(autouse=True)
def clear_in_memory_state(monkeypatch):
    with bot._sessions_lock:
        bot._sessions.clear()
    with bot._seen_lock:
        bot._seen_message_ids.clear()
        bot._seen_message_order.clear()
    monkeypatch.setattr(bot, "PAGE_ACCESS_TOKEN", "test-page-token")
    monkeypatch.setattr(bot, "VERIFY_TOKEN", "test-verify-token")
    monkeypatch.setattr(bot, "META_APP_SECRET", "test-app-secret")


@pytest.fixture
def client():
    bot.app.config.update(TESTING=True)
    return bot.app.test_client()


def signed_headers(body: bytes) -> dict[str, str]:
    digest = hmac.new(b"test-app-secret", body, hashlib.sha256).hexdigest()
    return {
        "Content-Type": "application/json",
        "X-Hub-Signature-256": f"sha256={digest}",
    }


def test_health_and_index_routes(client):
    health = client.get("/health")
    assert health.status_code == 200
    assert health.get_json() == {"ok": True, "app": bot.APP_NAME}

    index = client.get("/")
    assert index.status_code == 200
    assert index.get_json()["webhook"] == "/webhook"


def test_privacy_and_data_deletion_pages_are_available(client):
    privacy = client.get("/privacy")
    deletion = client.get("/data-deletion")
    assert privacy.status_code == 200
    assert "Privacy" in privacy.text
    assert deletion.status_code == 200
    assert "Data deletion instructions" in deletion.text


def test_webhook_verification_accepts_matching_token(client):
    response = client.get(
        "/webhook",
        query_string={
            "hub.mode": "subscribe",
            "hub.verify_token": "test-verify-token",
            "hub.challenge": "123456",
        },
    )
    assert response.status_code == 200
    assert response.text == "123456"


@pytest.mark.parametrize(
    "query",
    [
        {"hub.mode": "subscribe", "hub.verify_token": "wrong"},
        {"hub.mode": "unsubscribe", "hub.verify_token": "test-verify-token"},
        {},
    ],
)
def test_webhook_verification_rejects_invalid_requests(client, query):
    assert client.get("/webhook", query_string=query).status_code == 403


def test_signed_page_webhook_processes_each_messaging_event(client, monkeypatch):
    events = [
        {"sender": {"id": "user-1"}, "message": {"mid": "m1", "text": "hello"}},
        {
            "sender": {"id": "user-2"},
            "message": {"mid": "m2", "quick_reply": {"payload": "MENU_CUSTOM"}},
        },
    ]
    processed = []
    monkeypatch.setattr(bot, "process_messaging_event", processed.append)
    body = json.dumps({"object": "page", "entry": [{"messaging": events}]}).encode()

    response = client.post("/webhook", data=body, headers=signed_headers(body))

    assert response.status_code == 200
    assert response.text == "EVENT_RECEIVED"
    assert processed == events


def test_webhook_rejects_missing_or_invalid_signature(client):
    body = b'{"object":"page","entry":[]}'
    assert client.post("/webhook", data=body, content_type="application/json").status_code == 403
    assert (
        client.post(
            "/webhook",
            data=body,
            headers={
                "Content-Type": "application/json",
                "X-Hub-Signature-256": "sha256=not-valid",
            },
        ).status_code
        == 403
    )


def test_non_page_webhook_is_ignored(client):
    body = json.dumps({"object": "user", "entry": []}).encode()
    response = client.post("/webhook", data=body, headers=signed_headers(body))
    assert response.status_code == 200
    assert response.text == "Ignored"


def test_incoming_text_quick_reply_postback_and_attachment(monkeypatch):
    inputs = []
    messages = []
    monkeypatch.setattr(
        bot,
        "handle_user_input",
        lambda sender, value, display_text=None: inputs.append((sender, value, display_text)),
    )
    monkeypatch.setattr(bot, "send_text", lambda sender, text: messages.append((sender, text)))

    bot.process_messaging_event(
        {"sender": {"id": "u1"}, "message": {"mid": "m1", "text": "hello"}}
    )
    bot.process_messaging_event(
        {
            "sender": {"id": "u1"},
            "message": {
                "mid": "m2",
                "text": "Custom Sheet",
                "quick_reply": {"payload": "MENU_CUSTOM"},
            },
        }
    )
    bot.process_messaging_event(
        {"sender": {"id": "u1"}, "postback": {"payload": "MENU_FEATURES", "title": "Features"}}
    )
    bot.process_messaging_event(
        {"sender": {"id": "u1"}, "message": {"mid": "m3", "attachments": [{"type": "file"}]}}
    )

    assert inputs == [
        ("u1", "hello", "hello"),
        ("u1", "MENU_CUSTOM", "Custom Sheet"),
        ("u1", "MENU_FEATURES", "Features"),
    ]
    assert "does not edit uploaded files" in messages[0][1]


def test_echoes_and_duplicate_messages_are_ignored(monkeypatch):
    inputs = []
    monkeypatch.setattr(
        bot,
        "handle_user_input",
        lambda sender, value, display_text=None: inputs.append((sender, value)),
    )
    event = {"sender": {"id": "u1"}, "message": {"mid": "same", "text": "hello"}}
    bot.process_messaging_event(event)
    bot.process_messaging_event(event)
    bot.process_messaging_event(
        {"sender": {"id": "page"}, "message": {"mid": "echo", "text": "hello", "is_echo": True}}
    )
    assert inputs == [("u1", "hello")]


def test_main_and_template_menus_use_quick_replies(monkeypatch):
    payloads = []
    monkeypatch.setattr(bot, "call_send_api", lambda payload: payloads.append(payload))

    bot.send_main_menu("u1")
    bot.send_template_menu("u1")

    main_replies = payloads[0]["message"]["quick_replies"]
    template_replies = payloads[1]["message"]["quick_replies"]
    assert [item["payload"] for item in main_replies] == [
        "MENU_TEMPLATES",
        "MENU_CUSTOM",
        "MENU_FEATURES",
    ]
    assert len(template_replies) == 4
    assert all(len(item["title"]) <= 20 for item in main_replies + template_replies)


def test_complete_custom_sheet_conversation_sends_valid_xlsx(monkeypatch):
    sent_files = []
    monkeypatch.setattr(bot, "send_text", lambda *_: None)
    monkeypatch.setattr(bot, "send_quick_replies", lambda *_: None)
    monkeypatch.setattr(
        bot,
        "send_excel_file",
        lambda recipient, filename, content: sent_files.append((recipient, filename, content)),
    )

    bot.handle_user_input("u1", "MENU_CUSTOM")
    bot.handle_user_input("u1", "Date, Trainee, Result")
    bot.handle_user_input("u1", "12")
    bot.handle_user_input("u1", "Weekly Register")

    assert sent_files[0][0:2] == ("u1", "Weekly_Register.xlsx")
    sheet = load_workbook(io.BytesIO(sent_files[0][2])).active
    assert [sheet.cell(1, col).value for col in range(1, 4)] == ["Date", "Trainee", "Result"]
    assert sheet.max_row == 13
    assert bot.get_session("u1")["last_sheet"]["rows"] == 12


def test_input_validation_and_safe_filename():
    assert bot.parse_columns(" Date, Trainee Name, Result ") == ["Date", "Trainee Name", "Result"]
    assert bot.parse_row_count("500") == 500
    assert bot.safe_filename('  Weekly: Register?.xlsx  ') == "Weekly_Register.xlsx"

    with pytest.raises(ValueError, match="different"):
        bot.parse_columns("Name, name")
    with pytest.raises(ValueError, match="Excel may treat"):
        bot.parse_columns("Name, =HYPERLINK")
    with pytest.raises(ValueError, match="between"):
        bot.parse_row_count("501")


def test_feature_rule_parser_accepts_formula_totals_averages_and_chart():
    rules = bot.parse_feature_rules("D=B*C; TOTAL:D; AVERAGE:B; CHART:D", 4)
    assert rules == [
        {"type": "formula", "output": "D", "left": "B", "operator": "*", "right": "C"},
        {"type": "total", "columns": ["D"]},
        {"type": "average", "columns": ["B"]},
        {"type": "chart", "column": "D"},
    ]

    with pytest.raises(ValueError, match="outside"):
        bot.parse_feature_rules("E=B*C", 4)
    with pytest.raises(ValueError, match="circular"):
        bot.parse_feature_rules("B=B*C", 4)
    with pytest.raises(ValueError, match="Could not understand"):
        bot.parse_feature_rules("D=SUM(B:C)", 4)


def test_custom_workbook_contains_formula_separate_summaries_and_chart():
    rules = bot.parse_feature_rules("D=B*C; TOTAL:D; AVERAGE:B; CHART:D", 4)
    content = bot.build_custom_workbook(["Item", "Hours", "Rate", "Cost"], 3, "Costs", rules)
    sheet = load_workbook(io.BytesIO(content), data_only=False).active

    assert sheet["D2"].value == '=IF(OR(B2="",C2=""),"",B2*C2)'
    assert sheet["A5"].value == "TOTAL"
    assert sheet["D5"].value == "=SUM(D2:D4)"
    assert sheet["A6"].value == "AVERAGE"
    assert sheet["B6"].value == "=AVERAGE(B2:B4)"
    assert len(sheet._charts) == 1
    assert sheet.freeze_panes == "A2"
    assert sheet.auto_filter.ref == "A1:D4"
    assert sheet.tables["PaperworkTable"].ref == "A1:D4"


def test_total_for_column_a_keeps_a_visible_label():
    content = bot.build_custom_workbook(
        ["Hours", "Rate"],
        2,
        "Totals",
        [{"type": "total", "columns": ["A"]}],
    )
    sheet = load_workbook(io.BytesIO(content), data_only=False).active
    assert sheet["A4"].value == "=SUM(A2:A3)"
    assert sheet["C4"].value == "TOTAL"


@pytest.mark.parametrize(
    "builder, expected_filename",
    [
        (bot.build_attendance_template, "Training_Attendance_Register.xlsx"),
        (bot.build_assessment_template, "Practical_Assessment_Checklist.xlsx"),
        (bot.build_voc_template, "VOC_Tracker.xlsx"),
        (bot.build_training_record_template, "Daily_Training_Record.xlsx"),
    ],
)
def test_pre_made_templates_are_valid_workbooks(builder, expected_filename):
    filename, content = builder()
    workbook = load_workbook(io.BytesIO(content), data_only=False)
    assert filename == expected_filename
    assert workbook.active.title == "Paperwork"
    assert workbook.properties.creator == bot.APP_NAME
    assert content.startswith(b"PK")


def test_assessment_and_voc_template_special_features():
    _, assessment = bot.build_assessment_template()
    assessment_sheet = load_workbook(io.BytesIO(assessment)).active
    assert assessment_sheet.tables["PaperworkTable"].ref == "A7:F32"
    assert assessment_sheet.freeze_panes == "A8"

    _, voc = bot.build_voc_template()
    voc_sheet = load_workbook(io.BytesIO(voc), data_only=False).active
    assert "TODAY()" in voc_sheet["J2"].value
    assert voc_sheet["F2"].number_format == "dd/mm/yyyy"


class FakeResponse:
    def __init__(self, status_code=200, payload=None, text=""):
        self.status_code = status_code
        self._payload = payload if payload is not None else {}
        self.text = text
        self.ok = 200 <= status_code < 400

    def json(self):
        return self._payload


def test_send_api_uses_versioned_graph_endpoint_and_page_token(monkeypatch):
    calls = []

    def fake_post(url, **kwargs):
        calls.append((url, kwargs))
        return FakeResponse(payload={"recipient_id": "u1", "message_id": "m1"})

    monkeypatch.setattr(bot.requests, "post", fake_post)
    result = bot.call_send_api({"recipient": {"id": "u1"}, "message": {"text": "hello"}})

    assert result["message_id"] == "m1"
    assert calls[0][0].endswith("/v25.0/me/messages")
    assert calls[0][1]["params"] == {"access_token": "test-page-token"}
    assert calls[0][1]["timeout"] == bot.REQUEST_TIMEOUT_SECONDS


def test_excel_attachment_direct_upload(monkeypatch):
    calls = []

    def fake_post(url, **kwargs):
        calls.append((url, kwargs))
        return FakeResponse(payload={"recipient_id": "u1", "message_id": "m1"})

    monkeypatch.setattr(bot.requests, "post", fake_post)
    bot.send_excel_file("u1", "Register.xlsx", b"PK-test")

    assert len(calls) == 1
    assert calls[0][0].endswith("/me/messages")
    assert calls[0][1]["files"]["filedata"][0] == "Register.xlsx"
    assert calls[0][1]["files"]["filedata"][2].endswith("spreadsheetml.sheet")


def test_excel_attachment_falls_back_to_reusable_upload(monkeypatch):
    responses = [
        FakeResponse(400, {"error": {"message": "direct upload rejected"}}),
        FakeResponse(200, {"attachment_id": "attachment-123"}),
        FakeResponse(200, {"message_id": "m-final"}),
    ]
    calls = []

    def fake_post(url, **kwargs):
        calls.append((url, kwargs))
        return responses.pop(0)

    monkeypatch.setattr(bot.requests, "post", fake_post)
    bot.send_excel_file("u1", "Register.xlsx", b"PK-test")

    assert [url.rsplit("/", 1)[-1] for url, _ in calls] == [
        "messages",
        "message_attachments",
        "messages",
    ]
    assert calls[2][1]["json"]["message"]["attachment"]["payload"] == {
        "attachment_id": "attachment-123"
    }


def test_page_token_is_required(monkeypatch):
    monkeypatch.setattr(bot, "PAGE_ACCESS_TOKEN", "")
    with pytest.raises(RuntimeError, match="PAGE_ACCESS_TOKEN"):
        bot.call_send_api({})
