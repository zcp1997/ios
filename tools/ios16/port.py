#!/usr/bin/env python3
"""Rewrites the app's sources so SwiftUI follows its models on iOS 16.

Observation needs iOS 17. This puts swift-perception in its place: the macros take its names, and
every view reads its models inside `WithPerceptionTracking`, in `body` and in each closure SwiftUI
keeps and calls after `body` returned. It also makes the files of Siri's phrases. Running it again
changes nothing, so run it after a merge from upstream:

    python3 tools/ios16/port.py          # rewrite
    python3 tools/ios16/port.py --check  # exit 1 when something is left to rewrite
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
FOLDERS = ["Kettu", "KettuShare", "Packages/KettuKit/Sources", "Packages/KettuKit/Tests"]
# Hand-written for iOS 16, and the parts of the app that are not built.
SKIPPED = ["Kettu/iOS16/"]

NAMES = [
    (r"@Observable\b", "@Perceptible"),
    (r"@ObservationIgnored\b", "@PerceptionIgnored"),
    (r"(?<![\w.])withObservationTracking\b", "withPerceptionTracking"),
    (r"(?<![\w.])@Bindable\b", "@Perception.Bindable"),
    (r"^(\s*)import Observation\b", r"\1import Perception"),
]

# `Section` is the form's own (`Kettu/iOS16/Sections.swift`). These are SwiftUI's: the ones in menus,
# which the script finds, and the ones of these files, whose menus and lists take them from outside.
SYSTEM_SECTIONS = {
    "Kettu/Artifacts/ArtifactActions.swift", "Kettu/Home/HomeBotRow.swift", "Kettu/Home/HomeBotWork.swift",
    "Kettu/Home/HomeMenu.swift", "Kettu/Home/HomeProjects.swift", "Kettu/Home/HomeView.swift",
    "Kettu/Home/IdleBotsSheet.swift", "Kettu/Home/SelectSessionsPage.swift", "Kettu/Home/TaskRows.swift",
    "Kettu/Session/CommandBlock.swift", "Kettu/Session/EntryViews.swift", "Kettu/Surfaces/BrowserLiveView.swift",
    "Kettu/Usage/UsageView.swift",
}

# What SwiftUI calls after `body` returned: its closure is wrapped on its own.
CALLS = re.compile(
    r"(?<![\w.])(?:ForEach|GeometryReader|ScrollViewReader|TimelineView|DisclosureGroup|OutlineGroup"
    r"|AsyncImage|List|UIHostingConfiguration)(?=\s*[({])"
    r"|\.(?:sheet|popover|fullScreenCover|navigationDestination|chartOverlay|chartBackground)(?=\s*\()"
)
PARAMS = re.compile(r"\s*(?:\[[^\]]*\]\s*)?(?:\([^()]*\)|\$?\w+(?:\s*,\s*\w+)*)\s+in\b")
WRAP = "WithPerceptionTracking"
# The library's own of that name, for content that is not a view (`Kettu/iOS16/Tracking.swift`).
OTHER = "PerceptionTracking"


def mask(text):
    """The text with comments and string literals blanked, each character in its place."""
    out = list(text)
    size = len(text)

    def blank(start, end):
        for index in range(start, min(end, size)):
            if out[index] != "\n":
                out[index] = " "

    def string(at):
        hashes = 0
        while text[at + hashes] == "#":
            hashes += 1
        start, at = at, at + hashes
        quotes = '"""' if text.startswith('"""', at) else '"'
        at += len(quotes)
        close, escape = quotes + "#" * hashes, "\\" + "#" * hashes
        while at < size:
            if text.startswith(escape, at):
                at += len(escape)
                if at < size and text[at] == "(":
                    at = parens(at)
                else:
                    at += 1
            elif text.startswith(close, at):
                at += len(close)
                break
            else:
                at += 1
        blank(start, at)
        return at

    def parens(at):
        depth = 0
        while at < size:
            here = text[at]
            if here == '"' or here == "#" and re.match(r'#+"', text[at:at + 8]):
                at = string(at)
                continue
            depth += (here == "(") - (here == ")")
            at += 1
            if depth == 0:
                break
        return at

    at = 0
    while at < size:
        if text.startswith("//", at):
            end = text.find("\n", at)
            end = size if end < 0 else end
            blank(at, end)
            at = end
        elif text.startswith("/*", at):
            depth, start = 1, at
            at += 2
            while at < size and depth:
                if text.startswith("/*", at):
                    depth, at = depth + 1, at + 2
                elif text.startswith("*/", at):
                    depth, at = depth - 1, at + 2
                else:
                    at += 1
            blank(start, at)
        elif text[at] == '"' or text[at] == "#" and re.match(r'#+"', text[at:at + 8]):
            at = string(at)
        else:
            at += 1
    return "".join(out)


def closing(code, at):
    """Where the bracket at `at` closes."""
    pairs = {"(": ")", "{": "}", "[": "]"}
    stack = []
    for index in range(at, len(code)):
        here = code[index]
        if here in pairs:
            stack.append(pairs[here])
        elif stack and here == stack[-1]:
            stack.pop()
            if not stack:
                return index
    raise ValueError(f"unbalanced at {at}")


def own(code):
    """The code outside every nested brace."""
    out, depth = [], 0
    for here in code:
        depth -= here == "}"
        out.append(here if depth == 0 else " ")
        depth += here == "{"
    return "".join(out)


def apply(text, edits):
    for at, end, new in sorted(edits, key=lambda edit: (edit[0], edit[1]), reverse=True):
        text = text[:at] + new + text[end:]
    return text


def rename(text):
    code = mask(text)
    edits = []
    for pattern, new in NAMES:
        for hit in re.finditer(pattern, code, re.M):
            edits.append((hit.start(), hit.end(), hit.expand(new)))
    return apply(text, edits)


BODY = re.compile(
    r"^(?P<pad>[ \t]*)(?P<at>(?:@ViewBuilder\s+)?)(?P<access>(?:public |nonisolated )*)"
    r"(?P<what>var body: some (?P<kind>View|ToolbarContent)|func body\(content: Content\) -> some View)\s*\{",
    re.M,
)


def bodies(text):
    """`body` keeps the tracking alone, and what it drew goes to `tracked` as it stands."""
    code = mask(text)
    edits = []
    for hit in BODY.finditer(code):
        brace = hit.end() - 1
        inside = code[brace + 1:closing(code, brace)]
        if inside.lstrip().startswith((WRAP, OTHER)):
            continue
        method = hit["what"].startswith("func")
        call = "tracked(content: content)" if method else "tracked"
        kind = "View" if method else hit["kind"]
        wrap = WRAP if kind == "View" else OTHER
        decl = "func tracked(content: Content) -> some View" if method else f"var tracked: some {kind}"
        # A body that returns is no builder, and stays none.
        builder = "" if re.search(r"^\s*return\b", own(inside), re.M) and "@" not in hit["at"] else f"@{kind}Builder "
        pad = hit["pad"]
        head = f"{pad}{hit['access']}{hit['what']} {{ {wrap} {{ {call} }} }}\n{pad}{builder}private {decl} {{"
        edits.append((hit.start(), hit.end(), head))
    return apply(text, edits)


def closures(text, notes):
    code = mask(text)
    edits = []
    for hit in CALLS.finditer(code):
        at = hit.end()
        while code[at].isspace():
            at += 1
        if code[at] == "(":
            at = closing(code, at) + 1
            while at < len(code) and code[at] in " \t\n":
                at += 1
        # Not a function of the app's own of the same name.
        if hit[0] == ".sheet" and not re.match(r"\s*\(\s*(?:isPresented|item)\s*:", code[hit.end():]):
            continue
        line = text.count("\n", 0, hit.start()) + 1
        if at >= len(code) or code[at] != "{":
            if hit[0] not in ("List",) and "content" in code[hit.start():at]:
                notes.append((line, hit[0]))
            continue
        end = closing(code, at)
        after = re.match(r"\s*(\w+)\s*:\s*\{", code[end + 1:])
        if after and hit[0] not in ("DisclosureGroup",):
            notes.append((line, hit[0] + " " + after[1]))
            continue
        # `List { }` and `DisclosureGroup { }` without data still keep their closures lazy or call them at once.
        if hit[0] == "List" and code[hit.end():at].strip() in ("", "()"):
            continue
        params = PARAMS.match(code, at + 1)
        start = params.end() if params else at + 1
        inside = code[start:end]
        if inside.lstrip().startswith((WRAP, OTHER)) or not inside.strip():
            continue
        wrap = OTHER if in_braces(code, hit.start(), "Chart") else WRAP
        if not params and re.search(r"\$\d", inside):
            if re.search(r"\n\s*(let|var|if|switch|guard)\b", "\n" + own(inside)):
                notes.append((line, hit[0] + " $0"))
                continue
            edits.append((start, start, f" {wrap}(content:"))
            edits.append((end, end, ") "))
            continue
        if re.search(r"^\s*return\b", own(inside), re.M):
            notes.append((line, hit[0] + " return"))
            continue
        edits.append((start, start, f" {wrap} {{"))
        edits.append((end, end, "} "))
    return apply(text, edits)


def locks(text, name):
    """KettuKit has its own `Mutex`, in place of the one of `Synchronization`."""
    if not re.search(r"^\s*import Synchronization\n", text, re.M):
        return text
    module = "Foundation" if name.startswith("Packages/KettuKit/Sources/KettuKit/") else "KettuKit"
    has = re.search(rf"^\s*(@testable )?import {module}$", text, re.M)
    return re.sub(
        r"^([ \t]*)import Synchronization\n", "" if has else rf"\1import {module}\n", text, count=1, flags=re.M)


def imports(text, name):
    """Perception comes with KettuKit, which a view may not have needed before."""
    if name.startswith("Packages/KettuKit/Sources/KettuKit/") or not re.search(
        rf"\b(?:{WRAP}|{OTHER})\b|@Percepti", mask(text)):
        return text
    found = list(re.finditer(r"^[ \t]*(?:@\w+ )*import (?:\w+ )?(\w+).*\n", text, re.M))
    # `PerceptionTracking` is KettuKit's own.
    enough = {"KettuKit"} if re.search(rf"\b{OTHER}\b", mask(text)) else {"KettuKit", "Perception"}
    if not found or any(hit[1] in enough for hit in found):
        return text
    after = next((hit for hit in found if hit[1].lower() > "kettukit"), None)
    at = after.start() if after else found[-1].end()
    return f"{text[:at]}import KettuKit\n{text[at:]}"


def called(code, brace):
    """The code up to the name of what the brace at `brace` is the closure of."""
    before = code[:brace].rstrip()
    if before.endswith(")"):
        depth = 0
        for index in range(len(before) - 1, -1, -1):
            depth += {")": 1, "(": -1}.get(before[index], 0)
            if depth == 0:
                return before[max(0, index - 80):index].rstrip()
    return before[-80:]


def in_braces(code, at, names):
    """Whether the code at `at` is inside the braces of one of `names`."""
    depth = 0
    for index in range(at - 1, -1, -1):
        if code[index] == "}":
            depth += 1
        elif code[index] == "{":
            if depth:
                depth -= 1
            elif re.search(rf"(^|\W)({names})\b[^\n]*$", code[code.rfind("\n", 0, index) + 1:index]):
                return True
            elif re.search(rf"(^|\W)({names})$", called(code, index)):
                return True
    return False


def sections(text, name):
    code = mask(text)
    edits = [
        (hit.start(), hit.start(), "SwiftUI.")
        for hit in re.finditer(r"(?<![\w.])Section(?=\s*[({])", code)
        if name in SYSTEM_SECTIONS or in_braces(code, hit.start(), "Menu|contextMenu")
    ]
    return apply(text, edits)


def phrases():
    """The files of Siri's phrases, one for each language: iOS 16 does not read them from a catalog,
    which the target leaves out. Each phrase of a set is its own entry, under its English words."""
    catalog = ROOT / "Kettu/Resources/AppShortcuts.xcstrings"
    files = {}
    for entry in json.loads(catalog.read_text())["strings"].values():
        sets = {language: found["stringSet"]["values"] for language, found in entry["localizations"].items()}
        for language, values in sets.items():
            if len(values) != len(sets["en"]):
                sys.exit(f"{catalog.name}: {sets['en'][0]}: not as many phrases in {language}")
            lines = files.setdefault(language, ["// Made from AppShortcuts.xcstrings by tools/ios16/port.py.\n"])
            for key, value in zip(sets["en"], values):
                lines.append(f"{json.dumps(key, ensure_ascii=False)} = {json.dumps(value, ensure_ascii=False)};\n")
    return {catalog.parent / f"{language}.lproj/AppShortcuts.strings": "".join(lines) for language, lines in files.items()}


def main():
    check = "--check" in sys.argv
    changed = 0
    for path, text in phrases().items():
        if not path.exists() or path.read_text() != text:
            changed += 1
            if check:
                print(f"{path.relative_to(ROOT)}: not made")
            else:
                path.parent.mkdir(exist_ok=True)
                path.write_text(text)
    for folder in FOLDERS:
        for path in sorted((ROOT / folder).rglob("*.swift")):
            name = str(path.relative_to(ROOT))
            if any(name.startswith(skipped) for skipped in SKIPPED):
                continue
            old = path.read_text()
            notes = []
            new = locks(rename(old), name)
            if "SwiftUI" in new:
                new = sections(closures(bodies(new), notes), name)
            new = imports(new, name)
            for line, what in notes:
                print(f"{name}:{line}: by hand: {what}", file=sys.stderr)
            if new != old:
                changed += 1
                if check:
                    print(f"{name}: not ported")
                else:
                    path.write_text(new)
    print(f"{changed} files {'to rewrite' if check else 'rewritten'}")
    sys.exit(1 if check and changed else 0)


if __name__ == "__main__":
    main()
