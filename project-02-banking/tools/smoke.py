"""Самопроверка проекта: python tools/smoke.py --dsn DSN [--root PATH].

Создаёт временную БД, загружает 0_db/schema.sql и 0_db/data.sql, выполняет ваши файлы в порядке
из contracts.json и сообщает OK/FAIL/WARN по каждому шагу. Правильность результатов,
параллельная работа процедур и планы запросов НЕ проверяются: только что файлы на месте,
выполняются, соблюдают формат и контракт (имена колонок, объекты, сигнатуры).
"""
import argparse
import json
import re
import sys
import uuid
from dataclasses import dataclass
from pathlib import Path
from typing import Literal

sys.path.insert(0, str(Path(__file__).resolve().parent))

import psycopg  # noqa: E402
from psycopg import pq  # noqa: E402
from psycopg.conninfo import conninfo_to_dict, make_conninfo  # noqa: E402

import sqltext  # noqa: E402

DB_FILES = ("0_db/schema.sql", "0_db/data.sql")
T03_FILE = "2_tx/t03_report.sql"
STATEMENT_TIMEOUT_MS = 60_000  # как при полной проверке
TIMEOUT_MSG = ("запрос слишком медленный, выполнение прервано по времени; "
               "при проверке за него тоже будет 0")
ENCODING_MSG = "файл не в кодировке UTF-8, пересохраните как UTF-8"
NO_STATEMENT_MSG = "нет SQL-оператора"
NO_TX_CONTROL_MSG = ("COMMIT/ROLLBACK внутри процедуры запрещены: "
                     "транзакцией управляет вызывающий")
PROC_ARGS = {"transfer": 3, "accrue_interest": 1}
PROC_SIGNATURES = {
    "transfer": "transfer(p_from_number TEXT, p_to_number TEXT, p_amount NUMERIC)",
    "accrue_interest": "accrue_interest(p_date DATE)",
}

_QUERY_RE = re.compile(r"^\s*\(*\s*(SELECT|WITH)\b", re.IGNORECASE)
_INDEX_RE = re.compile(r"^\s*CREATE\s+(UNIQUE\s+)?INDEX\b", re.IGNORECASE)
_FOR_UPDATE_RE = re.compile(r"\bFOR\s+(NO\s+KEY\s+)?UPDATE\b", re.IGNORECASE)


@dataclass
class Check:
    step: str
    file: str
    status: Literal["OK", "FAIL", "WARN"]
    message: str


class SmokeError(Exception):
    """Нельзя начать проверку (БД недоступна, битый contracts.json)."""


def _err_text(e: Exception) -> str:
    code = getattr(e, "sqlstate", None)
    if code == "57014":
        return f"{code}: {TIMEOUT_MSG}"
    diag = getattr(e, "diag", None)
    msg = (diag.message_primary if diag is not None else None) or str(e).strip()
    msg = msg.splitlines()[0] if msg else type(e).__name__
    return f"{code}: {msg}" if code else msg


def _short(stmt: str, limit: int = 60) -> str:
    line = " ".join(stmt.split())
    return line if len(line) <= limit else line[:limit] + "…"


def _load_contract(root: Path) -> dict:
    path = root / "tools" / "contracts.json"
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise SmokeError(f"Не удалось прочитать {path}: {e}")


def _reset(conn) -> None:
    try:
        conn.rollback()
    except Exception:
        pass


def _guard(step: str, rel: str, fn) -> list[Check]:
    try:
        return fn()
    except UnicodeDecodeError:
        return [Check(step, rel, "FAIL", ENCODING_MSG)]
    except Exception as e:  # студент не должен видеть трейсбек
        return [Check(step, rel, "FAIL", f"внутренняя ошибка проверки: {type(e).__name__}: {e}")]


# ---------------------------------------------------------------- статические проверки


def _static_sql(root: Path, rel: str, contract: dict) -> tuple[list[Check], str | None]:
    """Возвращает (checks, текст файла | None, если выполнять его нельзя)."""
    path = root / rel
    if not path.is_file():
        return [Check("static", rel, "FAIL", "файл не найден")], None
    try:
        text = sqltext.read_sql(path)
    except UnicodeDecodeError:
        return [Check("static", rel, "FAIL", ENCODING_MSG)], None
    if rel in DB_FILES:
        return [Check("static", rel, "OK", "файл на месте")], text
    stmts = sqltext.split_statements(text)
    if not stmts:
        return [Check("static", rel, "FAIL", NO_STATEMENT_MSG)], None

    problems, warnings, runnable = [], [], True
    if rel.split("/")[0] in contract.get("forbidden_dirs", []):
        forbidden = sorted(set(sqltext.find_forbidden(text)))
        if forbidden:
            problems.append("запрещено использовать: " + ", ".join(forbidden)
                            + f" (вместо «сегодня» пишите дату {contract['today']})")
    query_files = {q["file"] for q in contract["queries"].values()}
    if rel in query_files and len(stmts) != 1:
        warnings.append(f"должен быть ровно один оператор SELECT/WITH, найдено операторов: {len(stmts)}; "
                        "проверяется результат последнего")
    if rel == contract["indexes"]["file"]:
        bad = [orig for orig, stripped in stmts if not _INDEX_RE.match(stripped)]
        if bad:
            problems.append(f"допустим только CREATE INDEX, а здесь: «{_short(bad[0])}»")
            runnable = False
        limit = contract["indexes"]["max"]
        if len(stmts) > limit:
            problems.append(f"индексов не больше {limit}, найдено: {len(stmts)}")
            runnable = False
    if rel == T03_FILE:
        selects = sum(1 for _, stripped in stmts if _QUERY_RE.match(stripped))
        if selects != 2:
            problems.append(f"{TWO_SELECTS_MSG} (найдено SELECT: {selects})")
    if problems:
        return [Check("static", rel, "FAIL", "; ".join(problems + warnings))], text if runnable else None
    if warnings:
        return [Check("static", rel, "WARN", "; ".join(warnings))], text
    return [Check("static", rel, "OK", f"операторов: {len(stmts)}")], text


def _static_md(root: Path, rel: str) -> list[Check]:
    path = root / rel
    if not path.is_file():
        return [Check("static", rel, "FAIL", "файл не найден")]
    try:
        text = path.read_bytes().decode("utf-8-sig")
    except UnicodeDecodeError:
        return [Check("static", rel, "FAIL", ENCODING_MSG)]
    if not text.strip():
        return [Check("static", rel, "FAIL", "файл пуст")]
    return [Check("static", rel, "OK", "файл на месте")]


# ---------------------------------------------------------------- выполнение


def _exec_file(conn, text: str) -> None:
    """Файл целиком одним запросом (несколько операторов — одна неявная транзакция)."""
    cur = conn.execute(text)
    while cur.nextset():
        pass


TWO_SELECTS_MSG = ("нужно ровно два SELECT: остатки по отделениям и общий остаток банка, "
                   "без SHOW и отладочных запросов")
DANGLING_MSG = ("транзакция осталась открытой и откатана: завершите BEGIN оператором "
                "COMMIT или ROLLBACK")


def _exec_script(conn, text: str) -> tuple[list[list[str]], bool]:
    """Как при полной проверке: оператор за оператором в autocommit, поэтому тестовый
    BEGIN; CALL …; ROLLBACK; в конце файла не откатывает CREATE выше. Возвращает имена колонок
    каждого результата и флаг «транзакция осталась открытой» (она откатывается)."""
    sets = []
    for stmt, _ in sqltext.split_statements(text):
        with conn.cursor() as cur:
            cur.execute(stmt, prepare=False)
            if cur.description is not None:
                cur.fetchall()
                sets.append([d.name for d in cur.description])
    dangling = conn.info.transaction_status != pq.TransactionStatus.IDLE
    if dangling:
        _reset(conn)
    return sets, dangling


def _run_checks(conn, rel: str, text: str) -> list[Check]:
    _, dangling = _exec_script(conn, text)
    return [Check("run", rel, "WARN", DANGLING_MSG) if dangling else Check("run", rel, "OK", "выполнен")]


def _run_query(conn, rel: str, text: str, columns: list[str]) -> Check:
    try:
        with conn.transaction(force_rollback=True):
            cur = conn.execute(text)
            got, rows = [], 0
            while True:                       # несколько операторов: считается последний набор строк
                if cur.description:
                    got, rows = [d.name for d in cur.description], cur.rowcount
                if not cur.nextset():
                    break
    except psycopg.Error as e:
        _reset(conn)
        return Check("run", rel, "FAIL", _err_text(e))
    if got != columns:
        return Check("run", rel, "FAIL",
                     f"колонки должны быть: {', '.join(columns)}; получены: "
                     f"{', '.join(got) if got else 'нет результата'}")
    if rows == 0:
        return Check("run", rel, "WARN", "запрос выполнен, но не вернул строк")
    return Check("run", rel, "OK", f"выполнен, строк: {rows}")


def _routines(conn, name: str) -> list[tuple]:
    return conn.execute(
        "SELECT p.prokind, p.pronargs, p.prosrc, p.pronargdefaults FROM pg_proc p "
        "WHERE p.pronamespace = 'public'::regnamespace AND p.proname = %s", (name,)
    ).fetchall()


def _call(conn, rel: str, name: str, call_sql: str) -> Check:
    try:
        with conn.transaction(force_rollback=True):   # данные не меняются
            conn.execute(call_sql)
    except psycopg.Error as e:
        _reset(conn)
        if getattr(e, "sqlstate", None) == "2D000":
            return Check("call", rel, "FAIL", f"{call_sql}: {NO_TX_CONTROL_MSG}")
        return Check("call", rel, "FAIL", f"{call_sql}: {_err_text(e)}")
    return Check("call", rel, "OK", f"{call_sql} выполнен (изменения откатаны)")


def _transfer_call(conn) -> str | None:
    rows = conn.execute(
        "SELECT number FROM account WHERE kind = 'current' AND status = 'active' "
        "AND balance >= 100 ORDER BY id LIMIT 2"
    ).fetchall()
    if len(rows) < 2:
        return None
    return f"CALL transfer('{rows[0][0]}', '{rows[1][0]}', 100.00)"


def _run_procedure(conn, rel: str, text: str, name: str, contract: dict) -> list[Check]:
    try:
        checks = _run_checks(conn, rel, text)
    except psycopg.Error as e:
        _reset(conn)
        return [Check("run", rel, "FAIL", _err_text(e))]
    found = _routines(conn, name)
    n = PROC_ARGS[name]                       # параметры сверх n допустимы, если у них есть DEFAULT
    procs = [r for r in found if r[0] == "p" and r[1] - r[3] <= n <= r[1]]
    if not procs:
        if any(r[0] == "f" for r in found):
            msg = f"{name} создана как функция, нужна процедура: CREATE PROCEDURE {PROC_SIGNATURES[name]}"
        elif found:
            msg = f"у процедуры {name} неверное число параметров, нужно: {PROC_SIGNATURES[name]}"
        else:
            msg = f"процедура не создана, нужна: CREATE PROCEDURE {PROC_SIGNATURES[name]}"
        return checks + [Check("object", rel, "FAIL", msg)]
    body = sqltext.strip_comments_and_strings(procs[0][2] or "")
    if _FOR_UPDATE_RE.search(body):
        checks.append(Check("object", rel, "OK", f"процедура {name} создана"))
    else:
        checks.append(Check("object", rel, "WARN",
                            f"процедура {name} создана, но в её теле нет FOR UPDATE: по заданию "
                            "строки account блокируются SELECT … FOR UPDATE в порядке возрастания id"))
    if name == "transfer":
        call_sql = _transfer_call(conn)
        if call_sql is None:
            return checks + [Check("call", rel, "FAIL",
                                   "не нашлось двух активных счетов для пробного перевода: "
                                   "данные 0_db/data.sql изменены?")]
    else:
        call_sql = f"CALL accrue_interest(DATE '{contract['today']}')"
    return checks + [_call(conn, rel, name, call_sql)]


def _run_report(conn, rel: str, text: str) -> list[Check]:
    """Как psql: оператор за оператором в autocommit (BEGIN … COMMIT — ваши)."""
    try:
        result, dangling = _exec_script(conn, text)
    except psycopg.Error as e:
        _reset(conn)
        return [Check("run", rel, "FAIL", _err_text(e))]
    sets = len(result)
    checks = []
    if dangling:
        checks.append(Check("run", rel, "WARN",
                            "транзакция осталась открытой: завершите отчёт оператором COMMIT"))
    if sets != 2:
        checks.append(Check("run", rel, "FAIL",
                            f"отчёт должен вернуть ровно два результата, получено: {sets}; {TWO_SELECTS_MSG}"))
    else:
        checks.append(Check("run", rel, "OK", f"выполнен, результатов: {sets}"))
    return checks


def _run_indexes(conn, rel: str, text: str) -> list[Check]:
    """Каждый CREATE INDEX — отдельно в autocommit (CONCURRENTLY допустим)."""
    stmts = sqltext.split_statements(text)
    for orig, _ in stmts:
        try:
            conn.execute(orig)
        except psycopg.Error as e:
            _reset(conn)
            return [Check("run", rel, "FAIL", f"«{_short(orig)}»: {_err_text(e)}")]
    return [Check("run", rel, "OK", f"выполнен, индексов: {len(stmts)}")]


def _run_view(conn, rel: str, text: str, view: dict) -> list[Check]:
    try:
        checks = _run_checks(conn, rel, text)
    except psycopg.Error as e:
        _reset(conn)
        return [Check("run", rel, "FAIL", _err_text(e))]
    name, materialized = view["name"], view["materialized"]
    row = conn.execute(
        "SELECT c.oid, c.relkind FROM pg_class c "
        "WHERE c.relnamespace = 'public'::regnamespace AND c.relname = %s", (name,)
    ).fetchone()
    want = "CREATE MATERIALIZED VIEW" if materialized else "CREATE VIEW"
    if row is None:
        return checks + [Check("object", rel, "FAIL", f"представление {name} не создано ({want})")]
    if row[1] != ("m" if materialized else "v"):
        kind = "материализованным" if materialized else "обычным"
        return checks + [Check("object", rel, "FAIL",
                               f"{name} должно быть {kind} представлением ({want})")]
    got = [r[0] for r in conn.execute(
        "SELECT attname FROM pg_attribute WHERE attrelid = %s AND attnum > 0 "
        "AND NOT attisdropped ORDER BY attnum", (row[0],)).fetchall()]
    if got != view["columns"]:
        return checks + [Check("object", rel, "FAIL",
                               f"колонки {name} должны быть: {', '.join(view['columns'])}; "
                               f"получены: {', '.join(got)}")]
    return checks + [Check("object", rel, "OK", f"{name} создано, колонок: {len(got)}")]


def _load_db(admin_db, root: Path, texts: dict) -> list[Check]:
    checks = []
    for rel in DB_FILES:
        text = texts.get(rel)
        if text is None:
            checks.append(Check("load", rel, "FAIL", "без этого файла проверка невозможна"))
            return checks
        try:
            _exec_file(admin_db, text)
        except psycopg.Error as e:
            _reset(admin_db)
            checks.append(Check("load", rel, "FAIL", _err_text(e)))
            return checks
        checks.append(Check("load", rel, "OK", "загружен"))
    return checks


def _run_all(conn, root: Path, contract: dict, texts: dict) -> list[Check]:
    queries = {q["file"]: q for q in contract["queries"].values()}
    procs = {p["file"]: name for name, p in contract["procedures"].items()}
    views = {v["file"]: v for v in contract["views"].values()}
    checks = []
    for rel in contract["run_order"]:
        text = texts.get(rel)
        if rel in DB_FILES or text is None:
            continue
        if rel in queries:
            fn = lambda rel=rel, text=text: [_run_query(conn, rel, text, queries[rel]["columns"])]
        elif rel in procs:
            fn = lambda rel=rel, text=text: _run_procedure(conn, rel, text, procs[rel], contract)
        elif rel == T03_FILE:
            fn = lambda rel=rel, text=text: _run_report(conn, rel, text)
        elif rel == contract["indexes"]["file"]:
            fn = lambda rel=rel, text=text: _run_indexes(conn, rel, text)
        elif rel in views:
            fn = lambda rel=rel, text=text: _run_view(conn, rel, text, views[rel])
        else:
            def fn(rel=rel, text=text):
                return _run_checks(conn, rel, text)
        checks += _guard("run", rel, fn)
    return checks


# ---------------------------------------------------------------- временная БД


_OWN_PUBLIC = """
ALTER SCHEMA public OWNER TO {role};
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT c.oid::regclass AS n FROM pg_class c
           WHERE c.relnamespace = 'public'::regnamespace AND c.relkind IN ('r', 'p') LOOP
    EXECUTE format('ALTER TABLE %s OWNER TO {role}', r.n);
  END LOOP;
END $$;
"""


def _with_temp_db(admin_dsn: str, fn):
    """fn(admin_db, student_conn, note) в свежей БД. Ваши файлы выполняются от имени временной
    роли без прав суперпользователя (владелец схемы public), как при полной проверке."""
    suffix = uuid.uuid4().hex[:8]
    name, role = f"smoke_{suffix}", f"smoke_{suffix}"
    try:
        admin = psycopg.connect(admin_dsn, autocommit=True, connect_timeout=10)
    except psycopg.Error as e:
        raise SmokeError(f"Не удалось подключиться к PostgreSQL: {_err_text(e)}")
    role_made = False
    try:
        try:
            admin.execute(f'CREATE DATABASE "{name}"')
        except psycopg.Error as e:
            raise SmokeError(f"Не удалось создать временную БД: {_err_text(e)}")
        try:
            try:
                admin_db = psycopg.connect(make_conninfo(admin_dsn, dbname=name), autocommit=True,
                                           connect_timeout=10)
            except psycopg.Error as e:
                raise SmokeError(f"Не удалось подключиться к временной БД: {_err_text(e)}")
            with admin_db:
                user_options = conninfo_to_dict(admin_dsn).get("options") or ""
                dsn = make_conninfo(admin_dsn, dbname=name, options=(
                    f"{user_options} -c statement_timeout={STATEMENT_TIMEOUT_MS}").strip())
                try:
                    conn = psycopg.connect(dsn, autocommit=True, connect_timeout=10)
                except psycopg.Error as e:
                    raise SmokeError(f"Не удалось подключиться к временной БД: {_err_text(e)}")
                with conn:
                    def as_student() -> Check | None:
                        nonlocal role_made
                        try:
                            admin.execute(f'CREATE ROLE "{role}" NOLOGIN')
                            role_made = True
                            admin_db.execute(_OWN_PUBLIC.format(role=f'"{role}"'))
                            conn.execute(f'SET ROLE "{role}"')
                            return None
                        except psycopg.Error as e:
                            _reset(conn)
                            return Check("load", "-", "WARN",
                                         "файлы выполняются от имени администратора: "
                                         f"не удалось создать временную роль ({_err_text(e)})")
                    return fn(admin_db, conn, as_student)
        finally:
            for msg in _cleanup(admin, name, role, role_made):
                print(f"[WARN] cleanup  -  {msg}", file=sys.stderr)
    finally:
        admin.close()


def _cleanup(admin, name: str, role: str, role_made: bool) -> list[str]:
    """Удаляет временную БД и роль; возвращает предупреждения, если не вышло."""
    warns = []
    try:
        admin.execute(f'DROP DATABASE IF EXISTS "{name}" WITH (FORCE)')
    except psycopg.Error:
        try:  # PostgreSQL до 13: без WITH (FORCE)
            admin.execute("SELECT pg_terminate_backend(pid) FROM pg_stat_activity "
                          "WHERE datname = %s AND pid <> pg_backend_pid()", (name,))
            admin.execute(f'DROP DATABASE IF EXISTS "{name}"')
        except psycopg.Error as e:
            warns.append(f"не удалось удалить временную БД {name}, удалите её вручную: {_err_text(e)}")
    if role_made:
        try:
            admin.execute(f'DROP ROLE IF EXISTS "{role}"')
        except psycopg.Error as e:
            warns.append(f"не удалось удалить временную роль {role}, удалите её вручную: {_err_text(e)}")
    return warns


def run_smoke(root: Path, admin_dsn: str) -> list[Check]:
    root = Path(root)
    contract = _load_contract(root)
    checks: list[Check] = []
    texts: dict[str, str] = {}
    sql_files = list(contract["run_order"]) + [contract["indexes"]["slow_queries"]]
    for rel in sql_files:
        res = _guard("static", rel, lambda rel=rel: _static_sql(root, rel, contract))
        if isinstance(res, tuple):
            res, text = res
            if text is not None and rel in contract["run_order"]:
                texts[rel] = text
        checks += res
    for rel in contract.get("answers", []):
        checks += _guard("static", rel, lambda rel=rel: _static_md(root, rel))

    def run(admin_db, conn, as_student) -> list[Check]:
        out = _load_db(admin_db, root, texts)
        if any(c.status == "FAIL" for c in out):
            return out
        note = as_student()
        if note is not None:
            out.append(note)
        return out + _run_all(conn, root, contract, texts)

    return checks + _with_temp_db(admin_dsn, run)


def format_report(checks: list[Check]) -> str:
    lines = [f"[{c.status}] {c.step}  {c.file or '-'}  {c.message}" for c in checks]
    n = {s: sum(1 for c in checks if c.status == s) for s in ("OK", "FAIL", "WARN")}
    lines.append(f"Итого: {n['OK']} OK, {n['FAIL']} FAIL, {n['WARN']} WARN")
    return "\n".join(lines)


def main(argv=None) -> int:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8")
        except Exception:
            pass
    p = argparse.ArgumentParser(description="Самопроверка проекта «Т-Банк: переводы»")
    p.add_argument("--dsn", required=True, help="DSN администратора PostgreSQL")
    p.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent,
                   help="корень проекта (по умолчанию родитель каталога tools/)")
    args = p.parse_args(argv)
    try:
        checks = run_smoke(args.root, args.dsn)
    except SmokeError as e:
        print(f"Ошибка: {e}", file=sys.stderr)
        return 2
    except psycopg.Error as e:
        print(f"Ошибка: нет связи с PostgreSQL: {_err_text(e)}", file=sys.stderr)
        return 2
    except Exception as e:  # студент не должен видеть трейсбек
        print(f"Ошибка: {type(e).__name__}: {e}", file=sys.stderr)
        return 2
    print(format_report(checks))
    return 1 if any(c.status == "FAIL" for c in checks) else 0


if __name__ == "__main__":
    sys.exit(main())
