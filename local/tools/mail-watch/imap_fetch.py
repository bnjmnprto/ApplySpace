#!/usr/bin/env python3
"""
imap_fetch.py: READ-ONLY IMAP fetcher for the Career-Ops mail watcher.

Prints recent messages as JSON lines on stdout:
  {"message_id", "from", "subject", "date", "body_snippet"}

Safety, enforced in code (see ReadOnlyIMAP):
  * the mailbox is opened with EXAMINE (select(readonly=True)), never SELECT;
  * bodies are fetched with BODY.PEEK[...], so the \\Seen flag never changes;
  * any command outside the allow-list (STORE, COPY, MOVE, EXPUNGE, APPEND,
    DELETE, CREATE, RENAME, UID STORE, ...) raises before it is sent.
  It never sends, deletes, moves, flags or modifies email.

The password is read from the macOS Keychain with /usr/bin/security; it is
never accepted on the command line, from the environment, or from a file.

  python3 -I imap_fetch.py --config local/mail-watch/config.json --since-days 14
  python3 -I imap_fetch.py --self-test
"""
import argparse
import datetime as dt
import email
import email.policy
import imaplib
import json
import re
import ssl
import subprocess
import sys

ALLOWED = {"CAPABILITY", "LOGIN", "AUTHENTICATE", "EXAMINE", "SEARCH", "FETCH", "LOGOUT", "NOOP", "CLOSE", "LIST", "UID"}
UID_ALLOWED = {"SEARCH", "FETCH"}


class ReadOnlyViolation(RuntimeError):
    pass


class ReadOnlyIMAP(imaplib.IMAP4_SSL):
    """IMAP4_SSL that refuses every command that could change the mailbox."""

    def _command(self, name, *args):  # noqa: D401 (imaplib internal hook)
        if name not in ALLOWED:
            raise ReadOnlyViolation(f"blocked IMAP command: {name}")
        if name == "UID":
            sub = (args[0] if args else "").upper() if isinstance(args[0] if args else "", str) else ""
            if sub not in UID_ALLOWED:
                raise ReadOnlyViolation(f"blocked IMAP command: UID {sub}")
        if name == "FETCH" or (name == "UID" and args and str(args[0]).upper() == "FETCH"):
            spec = " ".join(str(a) for a in args).upper()
            if "BODY[" in spec.replace("BODY.PEEK[", ""):
                raise ReadOnlyViolation("FETCH must use BODY.PEEK so messages stay unread")
        return super()._command(name, *args)

    def select(self, mailbox="INBOX", readonly=False):
        if not readonly:
            raise ReadOnlyViolation("mailbox must be opened read-only (EXAMINE)")
        return super().select(mailbox, readonly=True)


def keychain_password(service, account):
    out = subprocess.run(
        ["/usr/bin/security", "find-generic-password", "-s", service, "-a", account, "-w"],
        capture_output=True, text=True, timeout=30,
    )
    if out.returncode != 0:
        raise SystemExit(f"keychain: no password for service={service} account={account} (run setup-keychain.sh)")
    return out.stdout.rstrip("\n")


def text_of(msg, limit=4000):
    parts = []
    for part in msg.walk():
        if part.get_content_maintype() == "multipart" or part.get_filename():
            continue
        ctype = part.get_content_type()
        if ctype not in ("text/plain", "text/html"):
            continue
        try:
            body = part.get_content()
        except Exception:  # undecodable part: skip it
            continue
        if ctype == "text/html":
            body = re.sub(r"(?is)<(script|style).*?</\1>", " ", body)
            body = re.sub(r"(?s)<[^>]+>", " ", body)
        parts.append(body)
        if ctype == "text/plain":
            break
    text = re.sub(r"\s+", " ", " ".join(parts)).strip()
    return text[:limit]


def fetch(cfg, since_days):
    pw = keychain_password(cfg["keychain_service"], cfg["account"])
    ctx = ssl.create_default_context()
    m = ReadOnlyIMAP(cfg.get("host", "imap.mail.yahoo.com"), int(cfg.get("port", 993)), ssl_context=ctx)
    try:
        m.login(cfg["account"], pw)
        since = (dt.date.today() - dt.timedelta(days=since_days)).strftime("%d-%b-%Y")
        for folder in cfg.get("folders", ["INBOX"]):
            typ, _ = m.select(folder, readonly=True)
            if typ != "OK":
                print(json.dumps({"warning": f"cannot open {folder}"}), file=sys.stderr)
                continue
            typ, data = m.uid("SEARCH", None, "SINCE", since)
            uids = data[0].split() if typ == "OK" and data and data[0] else []
            for uid in uids[-int(cfg.get("max_messages", 300)):]:
                typ, msgdata = m.uid("FETCH", uid, "(BODY.PEEK[])")
                if typ != "OK" or not msgdata or not isinstance(msgdata[0], tuple):
                    continue
                msg = email.message_from_bytes(msgdata[0][1], policy=email.policy.default)
                print(json.dumps({
                    "message_id": (msg.get("Message-ID") or f"{folder}:{uid.decode()}").strip(),
                    "from": str(msg.get("From", "")),
                    "subject": str(msg.get("Subject", "")),
                    "date": str(msg.get("Date", "")),
                    "body_snippet": text_of(msg),
                }))
    finally:
        try:
            m.logout()
        except Exception:
            pass


def self_test():
    class Fake(ReadOnlyIMAP):
        def __init__(self):  # no network
            self.sent = []

    f = Fake()
    blocked = ["STORE", "COPY", "MOVE", "EXPUNGE", "APPEND", "DELETE", "CREATE", "RENAME", "SELECT", "SUBSCRIBE"]
    fails = 0
    for cmd in blocked:
        try:
            f._command(cmd, "1")
            print(f"FAIL: {cmd} was not blocked")
            fails += 1
        except ReadOnlyViolation:
            pass
    for args in [("STORE", "1", "+FLAGS", "(\\Deleted)"), ("COPY", "1", "Trash"), ("MOVE", "1", "Trash")]:
        try:
            f._command("UID", *args)
            print(f"FAIL: UID {args[0]} was not blocked")
            fails += 1
        except ReadOnlyViolation:
            pass
    try:
        f._command("FETCH", "1", "(BODY[])")
        print("FAIL: non-PEEK FETCH was not blocked")
        fails += 1
    except ReadOnlyViolation:
        pass
    try:
        f.select("INBOX")
        print("FAIL: writable SELECT was not blocked")
        fails += 1
    except ReadOnlyViolation:
        pass
    raw = b"From: Recruiter <r@acme.com>\r\nSubject: Interview invitation\r\nMessage-ID: <x@acme>\r\nContent-Type: text/html\r\n\r\n<p>We would like to <b>schedule an interview</b>.</p><script>x()</script>"
    body = text_of(email.message_from_bytes(raw, policy=email.policy.default))
    if body != "We would like to schedule an interview .":
        print(f"FAIL: html text extraction gave {body!r}")
        fails += 1
    print("imap_fetch self-test: " + (f"{fails} failed" if fails else "all passed"))
    return 1 if fails else 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--config")
    ap.add_argument("--since-days", type=int, default=14)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        sys.exit(self_test())
    cfg = json.load(open(a.config))
    if not cfg.get("enabled"):
        raise SystemExit("mail-watch is not authorized (config enabled=false); nothing fetched")
    fetch(cfg, a.since_days)
