#!/usr/bin/env python3
"""patch_self.py — AST write-target validator & /tmp rewriter for patch_self.sh."""

import ast
import os
import re
import sys


def main() -> int:
    if len(sys.argv) < 4:
        print("ERR:Usage: patch_self.py <py_path> <expected_patch> <resolved_tmp>")
        return 2

    py_path, exp_patch, tmp_dir = sys.argv[1:4]
    with open(py_path, encoding="utf-8", errors="replace") as f:
        src = f.read()

    if not src.strip():
        print("ERR:File is empty.")
        return 2

    if tmp_dir:
        rewritten = re.sub(
            r'(["\'])/tmp\1',
            rf'\1{tmp_dir}\1',
            src.replace("/tmp/", tmp_dir + "/"),
        )
        if rewritten != src:
            with open(py_path, "w", encoding="utf-8") as f:
                f.write(rewritten)
            src = rewritten
            print("REWRITTEN:1")

    try:
        tree = ast.parse(src, filename=py_path)
    except SyntaxError as e:
        print(f"ERR:Syntax error on line {e.lineno}: {e.msg}")
        return 2

    hints = (ast.Import, ast.ImportFrom, ast.Call, ast.Assign, ast.AnnAssign, ast.With, ast.FunctionDef)
    if not tree.body or not any(isinstance(n, hints) for n in ast.walk(tree)):
        print("ERR:No executable Python statements found.")
        return 2

    svars = {
        t.id: n.value.value
        for n in ast.walk(tree)
        if isinstance(n, ast.Assign)
        and isinstance(n.value, ast.Constant)
        and isinstance(n.value.value, str)
        for t in n.targets
        if isinstance(t, ast.Name)
    }

    def res(n):
        if isinstance(n, ast.Constant) and isinstance(n.value, str):
            return n.value
        if isinstance(n, ast.Name):
            return svars.get(n.id)
        if isinstance(n, ast.JoinedStr):
            return "".join(
                v.value if isinstance(v, ast.Constant) else (res(v.value) or "<expr>")
                for v in n.values
            )
        if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "join" and n.args:
            return "/".join(res(a) or "<expr>" for a in n.args)
        return None

    def wmode(m):
        return m is None or any(c in m for c in "wax+")

    writes = []
    unresolved = False

    def add(v):
        if v not in writes:
            writes.append(v)

    for n in ast.walk(tree):
        if not isinstance(n, ast.Call):
            continue
        fn = n.func
        if isinstance(fn, ast.Name) and fn.id == "open":
            m = res(n.args[1]) if len(n.args) >= 2 else "r"
            for kw in n.keywords:
                if kw.arg == "mode":
                    m = res(kw.value)
            if wmode(m):
                t = res(n.args[0]) if n.args else None
                if t:
                    add(t)
                else:
                    unresolved = True
                    add("<unresolved open()>")
        elif isinstance(fn, ast.Attribute) and fn.attr in ("write_text", "write_bytes", "open"):
            is_w = fn.attr != "open"
            if fn.attr == "open":
                m = res(n.args[0]) if n.args else "r"
                for kw in n.keywords:
                    if kw.arg == "mode":
                        m = res(kw.value)
                is_w = wmode(m)
            if is_w:
                t = (
                    res(fn.value.args[0])
                    if isinstance(fn.value, ast.Call)
                    and getattr(fn.value.func, "id", "") == "Path"
                    and fn.value.args
                    else (svars.get(fn.value.id) if isinstance(fn.value, ast.Name) else None)
                )
                if t:
                    add(t)
                else:
                    unresolved = True
                    add(f"<unresolved .{fn.attr}()>")
        elif isinstance(fn, ast.Attribute) and fn.attr in ("copy", "copy2", "copyfile", "move") and len(n.args) >= 2:
            t = res(n.args[1])
            if t:
                add(t)
            else:
                unresolved = True
                add(f"<unresolved .{fn.attr}()>")

    exact = {exp_patch, "update.patch", "./update.patch"}
    abs_ok = {os.path.abspath(p) for p in exact}
    pfxs = ["/tmp/"] + [
        p.rstrip("/") + "/"
        for p in (
            tmp_dir,
            os.environ.get("PREFIX", "") + "/tmp",
            "/data/data/com.termux/files/usr/tmp",
            os.environ.get("TMPDIR", ""),
        )
        if p.rstrip("/") not in ("", "/tmp")
    ]

    def ok(p):
        return (
            p in exact
            or os.path.abspath(p) in abs_ok
            or any(p.startswith(x) or os.path.abspath(p).startswith(x) for x in pfxs)
        )

    bad = [w for w in writes if w.startswith("<unresolved") or not ok(w)]
    for w in writes:
        print(f"WRITE:{w}")
    return 0 if writes and not bad and not unresolved else 1


if __name__ == "__main__":
    sys.exit(main())
