import re, subprocess, sys, xml.etree.ElementTree as ET

def center(node):
    b = re.findall(r"\d+", node.get("bounds", ""))
    if len(b) != 4:
        return None
    return ((int(b[0]) + int(b[2])) // 2, (int(b[1]) + int(b[3])) // 2)

def tap(x, y, what, long_press=False):
    if long_press:
        print(f"long-press {what} at {x},{y}")
        subprocess.run(["adb", "shell", "input", "swipe", str(x), str(y), str(x), str(y), "900"], check=False)
    else:
        print(f"tap {what} at {x},{y}")
        subprocess.run(["adb", "shell", "input", "tap", str(x), str(y)], check=False)

def main():
    args = sys.argv[1:]
    contains = "--contains" in args
    if contains:
        args.remove("--contains")
    long_press = "--long" in args
    if long_press:
        args.remove("--long")
    path = "/tmp/ui.xml"
    if "--file" in args:
        i = args.index("--file")
        path = args[i + 1]
        del args[i:i + 2]
    tree = ET.parse(path)
    nodes = [n for n in tree.iter("node") if n.get("text", "").strip() or n.get("content-desc", "").strip()]

    def label_of(n):
        return n.get("text", "").strip() or n.get("content-desc", "").strip()

    if len(args) == 1:
        for n in nodes:
            if label_of(n) == args[0]:
                c = center(n)
                if c:
                    tap(c[0], c[1], args[0], long_press)
                    return 0
        if contains:
            for n in nodes:
                if args[0] in label_of(n) and n.get("clickable") == "true":
                    c = center(n)
                    if c:
                        tap(c[0], c[1], args[0], long_press)
                        return 0
            for n in nodes:
                if args[0] in label_of(n):
                    c = center(n)
                    if c:
                        tap(c[0], c[1], args[0], long_press)
                        return 0
        print(f"not found: {args[0]}")
        return 1

    # row mode: <label> <button text> - tap the button on the same row as the label
    label, button = args[0], args[1]
    target = None
    for n in nodes:
        if label_of(n) == label:
            target = center(n)
            break
    if not target:
        print(f"label not found: {label}")
        return 1
    best = None
    for n in nodes:
        if label_of(n) == button:
            c = center(n)
            if c and abs(c[1] - target[1]) < 80:
                if best is None or abs(c[1] - target[1]) < abs(best[1] - target[1]):
                    best = c
    if best:
        tap(best[0], best[1], f"{button} on row {label}")
        return 0
    print(f"button {button} not found on row {label}")
    return 1

sys.exit(main())
