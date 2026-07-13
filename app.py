import hashlib
import hmac
import io
import json
import logging
import os
import re
import threading
import time
from collections import deque
from copy import deepcopy
from typing import Any

import requests
from dotenv import load_dotenv
from flask import Flask, Response, jsonify, request
from openpyxl import Workbook
from openpyxl.chart import BarChart, Reference
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter
from openpyxl.worksheet.table import Table, TableStyleInfo

load_dotenv()

APP_NAME = "Trainer Paperwork Tools"
PAGE_ACCESS_TOKEN = os.getenv("PAGE_ACCESS_TOKEN", "").strip()
VERIFY_TOKEN = os.getenv("VERIFY_TOKEN", "").strip()
META_APP_SECRET = os.getenv("META_APP_SECRET", "").strip()
GRAPH_API_VERSION = os.getenv("GRAPH_API_VERSION", "v25.0").strip()
GRAPH_BASE_URL = f"https://graph.facebook.com/{GRAPH_API_VERSION}"

MAX_COLUMNS = 20
MAX_ROWS = 500
SESSION_TTL_SECONDS = 60 * 60
REQUEST_TIMEOUT_SECONDS = 30

logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s %(levelname)s %(message)s",
)
logger = logging.getLogger(APP_NAME)

app = Flask(__name__)

_sessions: dict[str, dict[str, Any]] = {}
_sessions_lock = threading.Lock()
_seen_message_ids: set[str] = set()
_seen_message_order: deque[str] = deque(maxlen=1000)
_seen_lock = threading.Lock()

NAVY = "17365D"
BLUE = "5B9BD5"
LIGHT_BLUE = "D9EAF7"
WHITE = "FFFFFF"
LIGHT_GREY = "F2F2F2"
DARK_GREY = "404040"
GREEN = "70AD47"
AMBER = "FFC000"
RED = "C00000"
THIN_GREY = Side(style="thin", color="B7B7B7")


# ---------------------------------------------------------------------------
# Flask routes
# ---------------------------------------------------------------------------

@app.get("/")
def index() -> Response:
    return jsonify(
        {
            "app": APP_NAME,
            "status": "running",
            "webhook": "/webhook",
            "health": "/health",
        }
    )


@app.get("/health")
def health() -> Response:
    return jsonify({"ok": True, "app": APP_NAME})


@app.get("/privacy")
def privacy() -> Response:
    return Response(
        """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Trainer Paperwork Tools - Privacy</title></head><body>
<main><h1>Trainer Paperwork Tools - Privacy</h1>
<p>This Messenger bot uses the text you send only to create the Excel file you request and reply in the same conversation.</p>
<p>Conversation choices are held temporarily in server memory for up to one hour. They can disappear sooner if the service restarts. Generated Excel files are created in memory and sent directly to Messenger; this service does not keep copies.</p>
<p>Do not send medical records, identity documents, passwords, or other highly sensitive information. Meta processes Messenger data under its own terms and policies.</p>
<p>For a privacy question, contact the Trainer Paperwork Tools Facebook Page through Messenger.</p>
</main></body></html>""",
        mimetype="text/html",
    )


@app.get("/data-deletion")
def data_deletion() -> Response:
    return Response(
        """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Trainer Paperwork Tools - Data Deletion</title></head><body>
<main><h1>Data deletion instructions</h1>
<p>This prototype does not maintain a user account database or permanently store generated workbooks. Temporary conversation choices expire from server memory after up to one hour and can disappear sooner after a restart.</p>
<p>To request help or confirmation, message the Trainer Paperwork Tools Facebook Page with the words <strong>DATA DELETION REQUEST</strong>. Do not include passwords, tokens, or identity documents.</p>
</main></body></html>""",
        mimetype="text/html",
    )


@app.get("/webhook")
def verify_webhook() -> Response:
    mode = request.args.get("hub.mode")
    token = request.args.get("hub.verify_token")
    challenge = request.args.get("hub.challenge", "")

    if mode == "subscribe" and token and hmac.compare_digest(token, VERIFY_TOKEN):
        logger.info("Webhook verified by Meta.")
        return Response(challenge, status=200, mimetype="text/plain")

    logger.warning("Webhook verification failed.")
    return Response("Verification failed", status=403, mimetype="text/plain")


@app.post("/webhook")
def receive_webhook() -> Response:
    raw_body = request.get_data(cache=True)

    if not verify_meta_signature(raw_body):
        logger.warning("Rejected webhook with invalid or missing signature.")
        return Response("Invalid signature", status=403, mimetype="text/plain")

    payload = request.get_json(silent=True) or {}
    if payload.get("object") != "page":
        return Response("Ignored", status=200, mimetype="text/plain")

    try:
        for entry in payload.get("entry", []):
            for event in entry.get("messaging", []):
                process_messaging_event(event)
    except Exception:
        # Meta retries non-200 webhook responses. Log the failure, but return 200
        # to prevent an endless retry loop for a malformed individual event.
        logger.exception("Unhandled webhook processing error.")

    return Response("EVENT_RECEIVED", status=200, mimetype="text/plain")


# ---------------------------------------------------------------------------
# Webhook security and event handling
# ---------------------------------------------------------------------------

def verify_meta_signature(raw_body: bytes) -> bool:
    """
    Validate Meta's X-Hub-Signature-256 header.

    During initial local setup, META_APP_SECRET can be left blank. For a public
    deployment, set it so forged requests are rejected.
    """
    if not META_APP_SECRET:
        logger.warning("META_APP_SECRET is not set; webhook signature validation is disabled.")
        return True

    signature = request.headers.get("X-Hub-Signature-256", "")
    if not signature.startswith("sha256="):
        return False

    received = signature.removeprefix("sha256=")
    expected = hmac.new(
        META_APP_SECRET.encode("utf-8"),
        raw_body,
        hashlib.sha256,
    ).hexdigest()
    return hmac.compare_digest(received, expected)


def process_messaging_event(event: dict[str, Any]) -> None:
    sender_id = (event.get("sender") or {}).get("id")
    if not sender_id:
        return

    message = event.get("message") or {}
    postback = event.get("postback") or {}

    if message.get("is_echo"):
        return

    message_id = message.get("mid")
    if message_id and is_duplicate_message(message_id):
        return

    if postback:
        payload = str(postback.get("payload", "")).strip()
        handle_user_input(sender_id, payload, display_text=postback.get("title"))
        return

    quick_reply = message.get("quick_reply") or {}
    if quick_reply.get("payload"):
        handle_user_input(
            sender_id,
            str(quick_reply["payload"]).strip(),
            display_text=message.get("text"),
        )
        return

    text = str(message.get("text", "")).strip()
    if text:
        handle_user_input(sender_id, text, display_text=text)
        return

    if message.get("attachments"):
        send_text(
            sender_id,
            "I can generate new Excel files, but this version does not edit uploaded files. "
            "Type MENU to start.",
        )


def is_duplicate_message(message_id: str) -> bool:
    with _seen_lock:
        if message_id in _seen_message_ids:
            return True

        if len(_seen_message_order) == _seen_message_order.maxlen:
            oldest = _seen_message_order.popleft()
            _seen_message_ids.discard(oldest)

        _seen_message_order.append(message_id)
        _seen_message_ids.add(message_id)
        return False


# ---------------------------------------------------------------------------
# Conversation state
# ---------------------------------------------------------------------------

def get_session(sender_id: str) -> dict[str, Any]:
    now = time.time()
    with _sessions_lock:
        expired = [
            key
            for key, value in _sessions.items()
            if now - value.get("updated_at", now) > SESSION_TTL_SECONDS
        ]
        for key in expired:
            _sessions.pop(key, None)

        session = _sessions.setdefault(
            sender_id,
            {
                "step": "menu",
                "data": {},
                "last_sheet": None,
                "updated_at": now,
            },
        )
        session["updated_at"] = now
        return deepcopy(session)


def save_session(sender_id: str, session: dict[str, Any]) -> None:
    session["updated_at"] = time.time()
    with _sessions_lock:
        _sessions[sender_id] = deepcopy(session)


def reset_to_menu(sender_id: str, preserve_last_sheet: bool = True) -> dict[str, Any]:
    old = get_session(sender_id)
    new_session = {
        "step": "menu",
        "data": {},
        "last_sheet": old.get("last_sheet") if preserve_last_sheet else None,
        "updated_at": time.time(),
    }
    save_session(sender_id, new_session)
    return new_session


def handle_user_input(sender_id: str, value: str, display_text: str | None = None) -> None:
    cleaned = value.strip()
    normalized = cleaned.lower()

    if normalized in {"menu", "menu_home", "start", "help", "hi", "hello", "restart", "cancel"}:
        reset_to_menu(sender_id)
        send_main_menu(sender_id)
        return

    # Allow numbers at almost any point for older users who prefer typing.
    menu_aliases = {
        "1": "MENU_TEMPLATES",
        "2": "MENU_CUSTOM",
        "3": "MENU_FEATURES",
    }
    cleaned = menu_aliases.get(normalized, cleaned)

    session = get_session(sender_id)
    step = session.get("step", "menu")

    if cleaned == "MENU_TEMPLATES":
        session["step"] = "choose_template"
        session["data"] = {}
        save_session(sender_id, session)
        send_template_menu(sender_id)
        return

    if cleaned == "MENU_CUSTOM":
        session["step"] = "custom_columns"
        session["data"] = {}
        save_session(sender_id, session)
        send_text(
            sender_id,
            "CUSTOM SHEET\n\nType the column headings separated by commas.\n\n"
            "Example:\nDate, Trainee Name, Employee ID, Equipment, Result, Comments\n\n"
            f"Maximum: {MAX_COLUMNS} columns.\nType MENU at any time to start again.",
        )
        return

    if cleaned == "MENU_FEATURES":
        begin_feature_flow(sender_id, session)
        return

    if step == "menu":
        send_main_menu(sender_id)
    elif step == "choose_template":
        handle_template_choice(sender_id, cleaned)
    elif step == "custom_columns":
        handle_custom_columns(sender_id, session, cleaned)
    elif step == "custom_rows":
        handle_custom_rows(sender_id, session, cleaned)
    elif step == "custom_filename":
        handle_custom_filename(sender_id, session, cleaned)
    elif step == "feature_source":
        handle_feature_source(sender_id, session, cleaned)
    elif step == "feature_columns":
        handle_feature_columns(sender_id, session, cleaned)
    elif step == "feature_rows":
        handle_feature_rows(sender_id, session, cleaned)
    elif step == "feature_rules":
        handle_feature_rules(sender_id, session, cleaned)
    elif step == "feature_filename":
        handle_feature_filename(sender_id, session, cleaned)
    else:
        reset_to_menu(sender_id)
        send_main_menu(sender_id)


def send_main_menu(sender_id: str) -> None:
    send_quick_replies(
        sender_id,
        f"{APP_NAME}\n\nWhat would you like to make?\n\n"
        "1. Pre-made Templates\n"
        "2. Custom Sheet\n"
        "3. Add Features\n\n"
        "Tap a button or type 1, 2, or 3.",
        [
            ("1. Templates", "MENU_TEMPLATES"),
            ("2. Custom Sheet", "MENU_CUSTOM"),
            ("3. Add Features", "MENU_FEATURES"),
        ],
    )


def send_template_menu(sender_id: str) -> None:
    send_quick_replies(
        sender_id,
        "PRE-MADE TEMPLATES\n\nChoose a template:",
        [
            ("Attendance", "TEMPLATE_ATTENDANCE"),
            ("Assessment", "TEMPLATE_ASSESSMENT"),
            ("VOC Tracker", "TEMPLATE_VOC"),
            ("Training Record", "TEMPLATE_TRAINING"),
        ],
    )


# ---------------------------------------------------------------------------
# Template flow
# ---------------------------------------------------------------------------

def handle_template_choice(sender_id: str, value: str) -> None:
    aliases = {
        "1": "TEMPLATE_ATTENDANCE",
        "attendance": "TEMPLATE_ATTENDANCE",
        "2": "TEMPLATE_ASSESSMENT",
        "assessment": "TEMPLATE_ASSESSMENT",
        "3": "TEMPLATE_VOC",
        "voc": "TEMPLATE_VOC",
        "voc tracker": "TEMPLATE_VOC",
        "4": "TEMPLATE_TRAINING",
        "training": "TEMPLATE_TRAINING",
        "training record": "TEMPLATE_TRAINING",
    }
    selected = aliases.get(value.lower(), value)

    builders = {
        "TEMPLATE_ATTENDANCE": build_attendance_template,
        "TEMPLATE_ASSESSMENT": build_assessment_template,
        "TEMPLATE_VOC": build_voc_template,
        "TEMPLATE_TRAINING": build_training_record_template,
    }
    builder = builders.get(selected)
    if not builder:
        send_text(sender_id, "Please choose one of the template buttons, or type MENU.")
        send_template_menu(sender_id)
        return

    filename, workbook_bytes = builder()
    send_text(sender_id, "Creating your Excel template now.")
    send_excel_file(sender_id, filename, workbook_bytes)
    reset_to_menu(sender_id)
    send_quick_replies(
        sender_id,
        "Your template is attached. What next?",
        [
            ("Main Menu", "MENU_HOME"),
            ("Custom Sheet", "MENU_CUSTOM"),
            ("Add Features", "MENU_FEATURES"),
        ],
    )


# ---------------------------------------------------------------------------
# Custom sheet flow
# ---------------------------------------------------------------------------

def handle_custom_columns(sender_id: str, session: dict[str, Any], value: str) -> None:
    try:
        columns = parse_columns(value)
    except ValueError as exc:
        send_text(sender_id, f"{exc}\n\nPlease try again, or type MENU.")
        return

    session["data"]["columns"] = columns
    session["step"] = "custom_rows"
    save_session(sender_id, session)
    send_text(
        sender_id,
        f"Good. I found {len(columns)} columns.\n\n"
        f"How many blank data rows do you need? Type a number from 1 to {MAX_ROWS}.\n\n"
        "Example: 30",
    )


def handle_custom_rows(sender_id: str, session: dict[str, Any], value: str) -> None:
    try:
        rows = parse_row_count(value)
    except ValueError as exc:
        send_text(sender_id, f"{exc}\n\nPlease type a whole number, or type MENU.")
        return

    session["data"]["rows"] = rows
    session["step"] = "custom_filename"
    save_session(sender_id, session)
    send_text(
        sender_id,
        "What should the file be called?\n\n"
        "Example: Weekly Training Register\n\n"
        "You do not need to type .xlsx.",
    )


def handle_custom_filename(sender_id: str, session: dict[str, Any], value: str) -> None:
    filename = safe_filename(value)
    columns = session["data"]["columns"]
    rows = session["data"]["rows"]

    workbook_bytes = build_custom_workbook(
        columns=columns,
        rows=rows,
        title=filename.removesuffix(".xlsx").replace("_", " "),
    )
    send_text(sender_id, "Creating your custom Excel sheet now.")
    send_excel_file(sender_id, filename, workbook_bytes)

    session["last_sheet"] = {
        "columns": columns,
        "rows": rows,
        "title": filename.removesuffix(".xlsx").replace("_", " "),
    }
    session["step"] = "menu"
    session["data"] = {}
    save_session(sender_id, session)

    send_quick_replies(
        sender_id,
        "Your custom sheet is attached. You can now make another sheet or add formulas and a chart.",
        [
            ("Add Features", "MENU_FEATURES"),
            ("Main Menu", "MENU_HOME"),
        ],
    )


# ---------------------------------------------------------------------------
# Add-features flow
# ---------------------------------------------------------------------------

def begin_feature_flow(sender_id: str, session: dict[str, Any]) -> None:
    session["data"] = {}
    if session.get("last_sheet"):
        session["step"] = "feature_source"
        save_session(sender_id, session)
        send_quick_replies(
            sender_id,
            "ADD FEATURES\n\nUse the layout from your most recent custom sheet, or start a new layout?",
            [
                ("Use Last Layout", "FEATURE_LAST"),
                ("New Layout", "FEATURE_NEW"),
            ],
        )
    else:
        session["step"] = "feature_columns"
        save_session(sender_id, session)
        send_text(
            sender_id,
            "ADD FEATURES\n\nFirst, type the column headings separated by commas.\n\n"
            "Example:\nItem, Hours, Rate, Cost, Result, Total",
        )


def handle_feature_source(sender_id: str, session: dict[str, Any], value: str) -> None:
    aliases = {
        "last": "FEATURE_LAST",
        "use last": "FEATURE_LAST",
        "1": "FEATURE_LAST",
        "new": "FEATURE_NEW",
        "2": "FEATURE_NEW",
    }
    selected = aliases.get(value.lower(), value)

    if selected == "FEATURE_LAST":
        last_sheet = session.get("last_sheet")
        if not last_sheet:
            session["step"] = "feature_columns"
            save_session(sender_id, session)
            send_text(sender_id, "No previous layout is available. Please type the column headings.")
            return

        session["data"].update(deepcopy(last_sheet))
        session["step"] = "feature_rules"
        save_session(sender_id, session)
        send_feature_rule_help(sender_id, last_sheet["columns"])
        return

    if selected == "FEATURE_NEW":
        session["step"] = "feature_columns"
        save_session(sender_id, session)
        send_text(
            sender_id,
            "Type the column headings separated by commas.\n\n"
            "Example:\nItem, Hours, Rate, Cost, Result, Total",
        )
        return

    send_text(sender_id, "Tap Use Last Layout or New Layout, or type MENU.")


def handle_feature_columns(sender_id: str, session: dict[str, Any], value: str) -> None:
    try:
        columns = parse_columns(value)
    except ValueError as exc:
        send_text(sender_id, f"{exc}\n\nPlease try again, or type MENU.")
        return

    session["data"]["columns"] = columns
    session["step"] = "feature_rows"
    save_session(sender_id, session)
    send_text(
        sender_id,
        f"How many blank data rows do you need? Type 1 to {MAX_ROWS}.\n\nExample: 30",
    )


def handle_feature_rows(sender_id: str, session: dict[str, Any], value: str) -> None:
    try:
        rows = parse_row_count(value)
    except ValueError as exc:
        send_text(sender_id, f"{exc}\n\nPlease type a whole number, or type MENU.")
        return

    session["data"]["rows"] = rows
    session["data"]["title"] = "Custom Sheet With Features"
    session["step"] = "feature_rules"
    save_session(sender_id, session)
    send_feature_rule_help(sender_id, session["data"]["columns"])


def send_feature_rule_help(sender_id: str, columns: list[str]) -> None:
    mapping = "\n".join(
        f"{get_column_letter(index)} = {header}"
        for index, header in enumerate(columns, start=1)
    )
    send_text(
        sender_id,
        "Type one or more feature rules separated by semicolons.\n\n"
        "Examples:\n"
        "F=A+B\n"
        "TOTAL:F\n"
        "AVERAGE:B\n"
        "CHART:F\n\n"
        "Combined example:\n"
        "F=B*C; TOTAL:F; CHART:F\n\n"
        f"Your columns are:\n{mapping}",
    )


def handle_feature_rules(sender_id: str, session: dict[str, Any], value: str) -> None:
    columns = session["data"]["columns"]
    try:
        rules = parse_feature_rules(value, len(columns))
    except ValueError as exc:
        send_text(sender_id, f"{exc}\n\nPlease try again, or type MENU.")
        return

    session["data"]["rules"] = rules
    session["step"] = "feature_filename"
    save_session(sender_id, session)
    send_text(
        sender_id,
        "What should the finished file be called?\n\n"
        "Example: Training Hours With Totals",
    )


def handle_feature_filename(sender_id: str, session: dict[str, Any], value: str) -> None:
    filename = safe_filename(value)
    columns = session["data"]["columns"]
    rows = session["data"]["rows"]
    rules = session["data"]["rules"]
    title = session["data"].get("title") or filename.removesuffix(".xlsx").replace("_", " ")

    workbook_bytes = build_custom_workbook(
        columns=columns,
        rows=rows,
        title=title,
        rules=rules,
    )

    send_text(sender_id, "Creating the Excel sheet with your formulas and chart now.")
    send_excel_file(sender_id, filename, workbook_bytes)

    session["last_sheet"] = {
        "columns": columns,
        "rows": rows,
        "title": title,
    }
    session["step"] = "menu"
    session["data"] = {}
    save_session(sender_id, session)
    send_quick_replies(
        sender_id,
        "Your enhanced sheet is attached.",
        [
            ("Main Menu", "MENU_HOME"),
            ("Add Features", "MENU_FEATURES"),
        ],
    )


# ---------------------------------------------------------------------------
# Input validation
# ---------------------------------------------------------------------------

def parse_columns(raw: str) -> list[str]:
    columns = [clean_header(part) for part in raw.split(",")]
    columns = [column for column in columns if column]

    if len(columns) < 2:
        raise ValueError("Please enter at least 2 column headings separated by commas.")
    if len(columns) > MAX_COLUMNS:
        raise ValueError(f"Please use no more than {MAX_COLUMNS} columns.")

    if any(column.startswith(("=", "+", "-", "@")) for column in columns):
        raise ValueError(
            "Column headings cannot start with =, +, -, or @ because Excel may "
            "treat them as formulas."
        )

    lowered = [column.casefold() for column in columns]
    if len(set(lowered)) != len(lowered):
        raise ValueError("Each column heading must be different.")

    return columns


def clean_header(value: str) -> str:
    cleaned = re.sub(r"[\r\n\t]+", " ", value).strip()
    cleaned = re.sub(r"\s{2,}", " ", cleaned)
    return cleaned[:60]


def parse_row_count(raw: str) -> int:
    if not re.fullmatch(r"\d+", raw.strip()):
        raise ValueError("The row count must be a whole number.")

    rows = int(raw)
    if rows < 1 or rows > MAX_ROWS:
        raise ValueError(f"The row count must be between 1 and {MAX_ROWS}.")
    return rows


def safe_filename(raw: str) -> str:
    base = raw.strip().removesuffix(".xlsx")
    base = re.sub(r'[<>:"/\\|?*\x00-\x1F]', "", base)
    base = re.sub(r"\s+", "_", base).strip("._")
    base = base[:80] or "Trainer_Paperwork"
    return f"{base}.xlsx"


def parse_feature_rules(raw: str, column_count: int) -> list[dict[str, Any]]:
    chunks = [chunk.strip() for chunk in raw.split(";") if chunk.strip()]
    if not chunks:
        raise ValueError("No feature rules were found.")

    rules: list[dict[str, Any]] = []
    errors: list[str] = []

    for chunk in chunks:
        formula_match = re.fullmatch(
            r"([A-Za-z]{1,3})\s*=\s*([A-Za-z]{1,3})\s*([+\-*/])\s*([A-Za-z]{1,3})",
            chunk,
        )
        if formula_match:
            output, left, operator, right = [
                part.upper() for part in formula_match.groups()
            ]
            letters = [output, left, right]
            if any(column_letter_to_number(letter) > column_count for letter in letters):
                errors.append(f"'{chunk}' uses a column outside your sheet.")
                continue
            if output in {left, right}:
                errors.append(f"'{chunk}' would create a circular Excel formula.")
                continue
            rules.append(
                {
                    "type": "formula",
                    "output": output,
                    "left": left,
                    "operator": operator,
                    "right": right,
                }
            )
            continue

        aggregate_match = re.fullmatch(
            r"(TOTAL|AVERAGE)\s*:?\s*([A-Za-z]{1,3}(?:\s*,\s*[A-Za-z]{1,3})*)",
            chunk,
            flags=re.IGNORECASE,
        )
        if aggregate_match:
            operation = aggregate_match.group(1).upper()
            letters = [
                item.strip().upper()
                for item in aggregate_match.group(2).split(",")
            ]
            invalid = [
                letter
                for letter in letters
                if column_letter_to_number(letter) > column_count
            ]
            if invalid:
                errors.append(f"'{chunk}' uses a column outside your sheet.")
                continue
            rules.append(
                {
                    "type": operation.lower(),
                    "columns": letters,
                }
            )
            continue

        chart_match = re.fullmatch(
            r"CHART\s*:?\s*([A-Za-z]{1,3})",
            chunk,
            flags=re.IGNORECASE,
        )
        if chart_match:
            letter = chart_match.group(1).upper()
            if column_letter_to_number(letter) > column_count:
                errors.append(f"'{chunk}' uses a column outside your sheet.")
                continue
            rules.append({"type": "chart", "column": letter})
            continue

        errors.append(f"Could not understand '{chunk}'.")

    if errors:
        raise ValueError(" ".join(errors))
    if not rules:
        raise ValueError("No valid feature rules were found.")
    return rules


def column_letter_to_number(letter: str) -> int:
    result = 0
    for character in letter.upper():
        if not ("A" <= character <= "Z"):
            raise ValueError(f"Invalid column letter: {letter}")
        result = result * 26 + (ord(character) - ord("A") + 1)
    return result


# ---------------------------------------------------------------------------
# Excel generation
# ---------------------------------------------------------------------------

def new_workbook(title: str) -> tuple[Workbook, Any]:
    workbook = Workbook()
    workbook.properties.creator = APP_NAME
    workbook.properties.title = title
    workbook.properties.subject = "Training and assessment paperwork"
    sheet = workbook.active
    sheet.title = "Paperwork"
    return workbook, sheet


def build_custom_workbook(
    columns: list[str],
    rows: int,
    title: str,
    rules: list[dict[str, Any]] | None = None,
) -> bytes:
    workbook, sheet = new_workbook(title)
    create_professional_table(sheet, columns, rows)

    if rules:
        apply_feature_rules(sheet, columns, rows, rules)

    add_document_footer(sheet)
    return workbook_to_bytes(workbook)


def create_professional_table(sheet: Any, columns: list[str], rows: int) -> None:
    for column_number, header in enumerate(columns, start=1):
        cell = sheet.cell(row=1, column=column_number, value=header)
        cell.fill = PatternFill("solid", fgColor=NAVY)
        cell.font = Font(color=WHITE, bold=True, size=11)
        cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
        cell.border = Border(bottom=Side(style="medium", color=BLUE))

    sheet.row_dimensions[1].height = 32

    for row_number in range(2, rows + 2):
        for column_number in range(1, len(columns) + 1):
            cell = sheet.cell(row=row_number, column=column_number)
            cell.border = Border(
                left=THIN_GREY,
                right=THIN_GREY,
                top=THIN_GREY,
                bottom=THIN_GREY,
            )
            cell.alignment = Alignment(vertical="top", wrap_text=True)
            if row_number % 2 == 0:
                cell.fill = PatternFill("solid", fgColor=LIGHT_GREY)

    for column_number, header in enumerate(columns, start=1):
        suggested = max(12, min(32, len(header) + 4))
        sheet.column_dimensions[get_column_letter(column_number)].width = suggested

    sheet.freeze_panes = "A2"
    sheet.auto_filter.ref = f"A1:{get_column_letter(len(columns))}{rows + 1}"
    sheet.sheet_view.showGridLines = False
    sheet.print_title_rows = "1:1"
    sheet.page_setup.orientation = "landscape"
    sheet.page_setup.fitToWidth = 1
    sheet.page_setup.fitToHeight = 0
    sheet.sheet_properties.pageSetUpPr.fitToPage = True
    sheet.oddHeader.center.text = f"&B{APP_NAME}"
    sheet.oddFooter.left.text = "Generated by Trainer Paperwork Tools"
    sheet.oddFooter.right.text = "Page &P of &N"

    # A table gives Excel filter arrows and alternating row styling.
    table_ref = f"A1:{get_column_letter(len(columns))}{rows + 1}"
    table = Table(displayName="PaperworkTable", ref=table_ref)
    table.tableStyleInfo = TableStyleInfo(
        name="TableStyleMedium2",
        showFirstColumn=False,
        showLastColumn=False,
        showRowStripes=True,
        showColumnStripes=False,
    )
    sheet.add_table(table)


def apply_feature_rules(
    sheet: Any,
    columns: list[str],
    rows: int,
    rules: list[dict[str, Any]],
) -> None:
    summary_row = rows + 2
    chart_number = 0

    for rule in rules:
        rule_type = rule["type"]

        if rule_type == "formula":
            output = rule["output"]
            left = rule["left"]
            right = rule["right"]
            operator = rule["operator"]

            for row_number in range(2, rows + 2):
                sheet[f"{output}{row_number}"] = (
                    f'=IF(OR({left}{row_number}="",{right}{row_number}=""),"",'
                    f'{left}{row_number}{operator}{right}{row_number})'
                )
                sheet[f"{output}{row_number}"].number_format = "0.00"

        elif rule_type in {"total", "average"}:
            label = "TOTAL" if rule_type == "total" else "AVERAGE"
            target_columns = rule["columns"]
            label_column = 1 if "A" not in target_columns else len(columns) + 1
            label_cell = sheet.cell(row=summary_row, column=label_column, value=label)
            label_cell.font = Font(bold=True, color=WHITE)
            label_cell.fill = PatternFill("solid", fgColor=NAVY)

            function = "SUM" if rule_type == "total" else "AVERAGE"
            for letter in target_columns:
                cell = sheet[f"{letter}{summary_row}"]
                cell.value = f"={function}({letter}2:{letter}{rows + 1})"
                cell.font = Font(bold=True)
                cell.fill = PatternFill("solid", fgColor=LIGHT_BLUE)
                cell.number_format = "0.00"
                cell.border = Border(top=Side(style="medium", color=NAVY))
            summary_row += 1

        elif rule_type == "chart":
            chart_number += 1
            value_column = column_letter_to_number(rule["column"])
            chart = BarChart()
            chart.type = "col"
            chart.style = 10
            chart.title = f"{columns[value_column - 1]} Chart"
            chart.y_axis.title = columns[value_column - 1]
            chart.x_axis.title = columns[0]
            chart.height = 8
            chart.width = 14

            data = Reference(
                sheet,
                min_col=value_column,
                min_row=1,
                max_row=rows + 1,
            )
            categories = Reference(
                sheet,
                min_col=1,
                min_row=2,
                max_row=rows + 1,
            )
            chart.add_data(data, titles_from_data=True)
            chart.set_categories(categories)
            chart.legend = None

            anchor_column = get_column_letter(len(columns) + 2)
            anchor_row = 2 + ((chart_number - 1) * 16)
            sheet.add_chart(chart, f"{anchor_column}{anchor_row}")


def build_attendance_template() -> tuple[str, bytes]:
    columns = [
        "Date",
        "Trainee Name",
        "Employee ID",
        "Company",
        "Course / Unit",
        "Start Time",
        "Finish Time",
        "Trainer / Assessor",
        "Trainee Signature",
        "Comments",
    ]
    workbook, sheet = new_workbook("Training Attendance Register")
    create_professional_table(sheet, columns, 30)
    sheet.column_dimensions["B"].width = 24
    sheet.column_dimensions["E"].width = 26
    sheet.column_dimensions["H"].width = 24
    sheet.column_dimensions["I"].width = 22
    add_document_footer(sheet)
    return "Training_Attendance_Register.xlsx", workbook_to_bytes(workbook)


def build_assessment_template() -> tuple[str, bytes]:
    workbook, sheet = new_workbook("Practical Assessment Checklist")
    columns = [
        "Item",
        "Performance Criterion / Task",
        "Satisfactory (Y/N)",
        "Assessor Comments",
        "Candidate Initials",
        "Assessor Initials",
    ]
    create_professional_table(sheet, columns, 25)

    sheet.insert_rows(1, amount=6)
    details = [
        ("Candidate Name", ""),
        ("Employee ID", ""),
        ("Equipment / Unit", ""),
        ("Assessment Date", ""),
        ("Assessor Name", ""),
        ("Site / Location", ""),
    ]
    for row_number, (label, value) in enumerate(details, start=1):
        sheet.cell(row=row_number, column=1, value=label)
        sheet.cell(row=row_number, column=1).font = Font(bold=True, color=WHITE)
        sheet.cell(row=row_number, column=1).fill = PatternFill("solid", fgColor=NAVY)
        sheet.cell(row=row_number, column=2, value=value)
        sheet.merge_cells(
            start_row=row_number,
            start_column=2,
            end_row=row_number,
            end_column=6,
        )
        sheet.cell(row=row_number, column=2).border = Border(bottom=THIN_GREY)

    # Repair references after inserting the candidate details section.
    sheet.freeze_panes = "A8"
    sheet.auto_filter.ref = "A7:F32"
    table = sheet.tables["PaperworkTable"]
    table.ref = "A7:F32"
    sheet.print_title_rows = "1:7"
    sheet.column_dimensions["B"].width = 44
    sheet.column_dimensions["D"].width = 38
    add_document_footer(sheet)
    return "Practical_Assessment_Checklist.xlsx", workbook_to_bytes(workbook)


def build_voc_template() -> tuple[str, bytes]:
    columns = [
        "Employee Name",
        "Employee ID",
        "Employer",
        "Equipment / Competency",
        "VOC Date",
        "Expiry Date",
        "Assessor",
        "Result",
        "Evidence Reference",
        "Status",
        "Notes",
    ]
    workbook, sheet = new_workbook("Verification of Competency Tracker")
    create_professional_table(sheet, columns, 50)

    for row_number in range(2, 52):
        sheet[f"J{row_number}"] = (
            f'=IF(F{row_number}="","",IF(F{row_number}<TODAY(),"EXPIRED",'
            f'IF(F{row_number}<=TODAY()+30,"DUE SOON","CURRENT")))'
        )
        sheet[f"E{row_number}"].number_format = "dd/mm/yyyy"
        sheet[f"F{row_number}"].number_format = "dd/mm/yyyy"

    sheet.column_dimensions["A"].width = 24
    sheet.column_dimensions["D"].width = 28
    sheet.column_dimensions["I"].width = 24
    sheet.column_dimensions["K"].width = 30
    add_document_footer(sheet)
    return "VOC_Tracker.xlsx", workbook_to_bytes(workbook)


def build_training_record_template() -> tuple[str, bytes]:
    columns = [
        "Date",
        "Shift",
        "Trainee",
        "Employee ID",
        "Equipment",
        "Training Activity",
        "Hours",
        "Progress / Outcome",
        "Trainer",
        "Follow-up Required",
        "Comments",
    ]
    workbook, sheet = new_workbook("Daily Training Record")
    create_professional_table(sheet, columns, 30)
    sheet.column_dimensions["F"].width = 34
    sheet.column_dimensions["H"].width = 30
    sheet.column_dimensions["K"].width = 34
    for row_number in range(2, 32):
        sheet[f"G{row_number}"].number_format = "0.00"
    add_document_footer(sheet)
    return "Daily_Training_Record.xlsx", workbook_to_bytes(workbook)


def add_document_footer(sheet: Any) -> None:
    sheet.sheet_properties.pageSetUpPr.fitToPage = True
    sheet.page_margins.left = 0.25
    sheet.page_margins.right = 0.25
    sheet.page_margins.top = 0.5
    sheet.page_margins.bottom = 0.5


def workbook_to_bytes(workbook: Workbook) -> bytes:
    output = io.BytesIO()
    workbook.save(output)
    output.seek(0)
    return output.read()


# ---------------------------------------------------------------------------
# Messenger Send API
# ---------------------------------------------------------------------------

def require_page_token() -> None:
    if not PAGE_ACCESS_TOKEN:
        raise RuntimeError("PAGE_ACCESS_TOKEN is not configured.")


def send_text(recipient_id: str, text: str) -> None:
    payload = {
        "recipient": {"id": recipient_id},
        "messaging_type": "RESPONSE",
        "message": {"text": text[:2000]},
    }
    call_send_api(payload)


def send_quick_replies(
    recipient_id: str,
    text: str,
    options: list[tuple[str, str]],
) -> None:
    quick_replies = [
        {
            "content_type": "text",
            "title": title[:20],
            "payload": payload,
        }
        for title, payload in options[:13]
    ]
    payload = {
        "recipient": {"id": recipient_id},
        "messaging_type": "RESPONSE",
        "message": {
            "text": text[:2000],
            "quick_replies": quick_replies,
        },
    }
    call_send_api(payload)


def call_send_api(payload: dict[str, Any]) -> dict[str, Any]:
    require_page_token()
    response = requests.post(
        f"{GRAPH_BASE_URL}/me/messages",
        params={"access_token": PAGE_ACCESS_TOKEN},
        json=payload,
        timeout=REQUEST_TIMEOUT_SECONDS,
    )
    return parse_graph_response(response)


def send_excel_file(recipient_id: str, filename: str, content: bytes) -> None:
    """
    Upload an XLSX file directly in a Messenger message.

    This avoids relying on Render's temporary filesystem or a public file URL.
    """
    require_page_token()
    message = {
        "attachment": {
            "type": "file",
            "payload": {},
        }
    }
    data = {
        "recipient": json.dumps({"id": recipient_id}),
        "messaging_type": "RESPONSE",
        "message": json.dumps(message),
    }
    files = {
        "filedata": (
            filename,
            content,
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        )
    }

    response = requests.post(
        f"{GRAPH_BASE_URL}/me/messages",
        params={"access_token": PAGE_ACCESS_TOKEN},
        data=data,
        files=files,
        timeout=REQUEST_TIMEOUT_SECONDS,
    )

    try:
        parse_graph_response(response)
    except RuntimeError:
        logger.warning("Direct file send failed. Trying Attachment Upload API fallback.")
        attachment_id = upload_reusable_attachment(filename, content)
        payload = {
            "recipient": {"id": recipient_id},
            "messaging_type": "RESPONSE",
            "message": {
                "attachment": {
                    "type": "file",
                    "payload": {"attachment_id": attachment_id},
                }
            },
        }
        call_send_api(payload)


def upload_reusable_attachment(filename: str, content: bytes) -> str:
    message = {
        "attachment": {
            "type": "file",
            "payload": {"is_reusable": True},
        }
    }
    files = {
        "filedata": (
            filename,
            content,
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        )
    }
    response = requests.post(
        f"{GRAPH_BASE_URL}/me/message_attachments",
        params={"access_token": PAGE_ACCESS_TOKEN},
        data={"message": json.dumps(message)},
        files=files,
        timeout=REQUEST_TIMEOUT_SECONDS,
    )
    result = parse_graph_response(response)
    attachment_id = result.get("attachment_id")
    if not attachment_id:
        raise RuntimeError("Meta did not return an attachment_id.")
    return str(attachment_id)


def parse_graph_response(response: requests.Response) -> dict[str, Any]:
    try:
        result = response.json()
    except ValueError:
        result = {"raw": response.text[:1000]}

    if not response.ok:
        logger.error(
            "Meta Graph API error: status=%s response=%s",
            response.status_code,
            result,
        )
        raise RuntimeError(
            f"Meta Graph API request failed with HTTP {response.status_code}."
        )

    logger.info("Meta Graph API request succeeded.")
    return result


if __name__ == "__main__":
    port = int(os.getenv("PORT", "5000"))
    app.run(host="0.0.0.0", port=port, debug=os.getenv("FLASK_DEBUG") == "1")
