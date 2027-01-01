#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that the SystemVerilog that Sail generates loses no result.  It changes nothing, and stops at text that it does not know.

Usage: sail_versions.py [--top <module>] <spec.sv>...      (the top is sail_toplevel if not given)
From Python: faults(text, top) gives a list of lines, empty if nothing is lost, and the number of modules in use.
The lost exceptions are https://github.com/rems-project/sail/issues/1913.

Sail writes every function as a module in single-assignment form.  The versions of one variable have the names v_0, v_1, v_2 and so on, and where paths join,
a new version takes its value from older ones.  So in each module that the top uses:
  EARLY   an output from which a later version of the same variable takes its value.  The caller then gets a result from the middle of the function.
  LOST    an exception that a call or an assignment gives, and that no chain of values brings to the exception output.  A use as a condition does not count.
  KIND    the same as EARLY for sail_current_exception, which says which exception it is.  This is only a warning: no claim may read that signal.
"""

import re
import sys

EXCEPTION, KIND = "sail_have_exception", "sail_current_exception"
VERSION = re.compile(r"^(\w+?)_(\d+)$")
NAME = r"[A-Za-z_]\w*"
PRINTS = ("print", "print_endline", "prerr", "prerr_endline")  # of Sail's library.  They give only text


class Unknown(Exception):
    pass


def split(text, separator):
    """at the separators outside of all brackets"""
    parts, depth, last = [], 0, 0
    for i, ch in enumerate(text):
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
            if depth < 0:
                raise Unknown(f"brackets: {text[:120]}")
        elif ch == separator and depth == 0:
            parts.append(text[last:i])
            last = i + 1
    if depth:
        raise Unknown(f"brackets: {text[:120]}")
    return parts + [text[last:]]


def bare(expression):
    """without brackets around all of it"""
    expression = expression.strip()
    while expression.startswith("("):
        depth = 0
        for i, ch in enumerate(expression):
            depth += (ch in "([{") - (ch in ")]}")
            if depth == 0:
                break
        if i != len(expression) - 1:
            break
        expression = expression[1:-1].strip()
    return expression


def values(expression):
    """the values that a tree of c ? a : b can give, without the conditions"""
    expression = bare(expression)
    first = split(expression, "?")
    if len(first) == 1:
        return [expression]
    rest, depth, level = expression[len(first[0]) + 1 :], 0, 0
    for i, ch in enumerate(rest):
        depth += (ch in "([{") - (ch in ")]}")
        if depth == 0 and ch == "?":
            level += 1
        elif depth == 0 and ch == ":":
            if level == 0:
                return values(rest[:i]) + values(rest[i + 1 :])
            level -= 1
    raise Unknown(f"?: {expression[:120]}")


def given_by(expression):
    """the signals whose value an exception can take, and "1" for the constant.  c && e is what is left of c ? e : 0"""
    found = set()
    for value in values(expression):
        alternatives = [p for p in split(value, "|") if p.strip()]
        factors = [f for f in split(value, "&") if f.strip()]
        if len(alternatives) > 1:
            for part in alternatives:
                found |= given_by(part)
        elif len(factors) > 1:
            carriers = [f for f in factors if not bare(f).startswith("!") and re.search(rf"\b{EXCEPTION}", f)]
            if len(carriers) != 1:
                raise Unknown(f"an exception and {len(carriers)} signals in {value[:120]}")
            found |= given_by(carriers[0])
        elif re.fullmatch(NAME, value):
            found.add(value)
        elif re.fullmatch(r"1'[hb]1", value):
            found.add("1")
        elif not re.fullmatch(r"1'[hb]0", value):
            raise Unknown(f"the value {value[:120]} of an exception")
    return found


def port_name(port):
    found = re.fullmatch(rf"(?:input|output|inout)\b.*?\b({NAME})\s*(?:\[[^\]]*\]\s*)*", port.strip(), re.DOTALL)
    if not found or port.strip().startswith("inout"):
        raise Unknown(f"port {port.strip()[:120]}")
    return found[1]


class Module:
    def __init__(self, name, ports, body):
        self.name, self.calls, self.assigns = name, [], []
        self.ports, direction = [], ""
        for port in (p.strip() for p in split(ports, ",") if p.strip()):
            if re.match(r"(input|output|inout)\b", port):
                direction = port.split()[0]
            elif not direction:
                raise Unknown(f"port {port[:120]}")
            else:
                port = f"{direction} {port}"  # a list: input logic a, b
            self.ports.append((port_name(port), direction == "output"))
        self.declared = set()
        self.text = body

    def parse(self, modules):
        body = re.sub(r"\b(always_comb(?:\s+\w+\s*:)?|initial|begin(?:\s*:\s*\w+)?|end|generate|endgenerate)\b", ";", self.text)
        for statement in split(body, ";"):
            s = " ".join(statement.split())
            if not s or re.fullmatch(r"(else )?\$fatal\(.*\)|(else )?\$(finish|display|write)(\(.*\))?|else", s):
                continue
            if re.fullmatch(r"if \(.*\)", s) or re.fullmatch(r"(\w+ ?: ?)?(assert|assume|cover) ?\(.*\)", s):  # a claim about the model.  It gives no value
                continue
            if re.fullmatch(rf"\({NAME}, sail_stdout_\d+\) = (?:{'|'.join(PRINTS)}) ?\(.*\)", s):
                continue
            call = re.fullmatch(rf"({NAME}) (?:#\(.*?\) ?)?({NAME}) ?\((.*)\)", s)
            if call:
                callee = call[1].removesuffix("__box")
                if callee in PRINTS and callee not in modules:
                    continue
                if callee not in modules:
                    raise Unknown(f"{self.name} calls {callee}, which is not in the file")
                given = [a.strip() for a in split(call[3], ",")] if call[3].strip() else []
                ports = modules[callee].ports
                if given and all(a.startswith(".") for a in given):
                    named = {}
                    for a in given:
                        connection = re.fullmatch(rf"\.({NAME}) ?\((.*)\)|\.({NAME})|\.\*", a)
                        if not connection or a == ".*":
                            raise Unknown(f"{self.name}: connection {a[:60]}")
                        named[connection[1] or connection[3]] = connection[2] if connection[1] else connection[3]
                    given = [named.get(p, "") for p, _ in ports]
                if len(given) != len(ports):
                    raise Unknown(f"{self.name}: {len(given)} connections of the {len(ports)} of {callee}")
                self.calls.append((callee, [(a, output) for a, (_, output) in zip(given, ports)]))
                continue
            assign = re.fullmatch(rf"(?:assign )?({NAME})((?:\.\w+|\[[^\]]*\])*) ?<?= ?(.*)", s)
            if assign and "=" not in s[: assign.start(3) - 2]:
                self.assigns.append((assign[1], assign[3]))
                continue
            element = re.fullmatch(rf"foreach ?\(({NAME})\[(\w+)\]\) ?({NAME})\[\2\] = (.*)", s)  # all elements of an array
            if element:
                self.assigns.append((element[3], element[4]))
                continue
            declaration = re.fullmatch(
                rf"(?:automatic )?(?!return|for|case|while|if|else)({NAME})(?: signed| unsigned)?((?: ?\[[^\]]*\])*) ?({NAME})((?: ?\[[^\]]*\])*)", s
            )
            if declaration:
                self.declared.add(declaration[3])
                continue
            raise Unknown(f"{self.name}: {s[:160]}")


def read(text):
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.DOTALL)
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r'"[^"\n]*"', '""', text)
    text = re.sub(r"\(\*[^)]*\*\)", "", text)
    modules = {}
    for part in re.findall(r"(?ms)^\s*module\b(.*?)\bendmodule\b", text):
        head = re.match(rf"\s*(?:automatic )?({NAME})\s*(?:#\s*\(parameter [^()]*\)\s*)?(?=[(;])", part)
        if not head:
            raise Unknown(f"module{part[:80]}")
        rest = part[head.end() :]
        depth = end = 0
        if rest.startswith("("):
            for end, ch in enumerate(rest):
                depth += (ch == "(") - (ch == ")")
                if depth == 0:
                    break
            end += 1
        if not rest[end:].lstrip().startswith(";"):
            raise Unknown(f"module {head[1]}: no ; after the ports")
        if head[1] in modules:
            raise Unknown(f"two modules {head[1]}")
        modules[head[1]] = Module(head[1], rest[1 : end - 1] if end else "", rest[end:].lstrip()[1:])
    return modules


def faults(text, top="sail_toplevel"):
    modules = read(text)
    if top not in modules:
        raise Unknown(f"no module {top}")
    used, todo = set(), [top]
    while todo:
        name = todo.pop()
        if name not in used:
            used.add(name)
            modules[name].parse(modules)
            todo += [callee for callee, _ in modules[name].calls]
    found = []
    for name in sorted(used):
        found += module_faults(modules[name], name == top)
    return found, len(used)


def is_exception(signal):
    return re.fullmatch(rf"{EXCEPTION}(_\d+)?", signal) is not None


def module_faults(m, is_top):
    found = []
    outputs = [p for p, output in m.ports if output]
    if is_top and EXCEPTION in m.declared:
        outputs.append(EXCEPTION)
    given = {left for left, _ in m.assigns} | {a for _, args in m.calls for a, output in args if output}
    if odd := {a for a in given if a and not re.fullmatch(rf"{NAME}((\.\w+)|(\[[^\]]*\]))*", a)}:
        raise Unknown(f"{m.name}: a call gives a result to {min(odd)[:60]}")
    # what each exception takes as a value, and which ones can be 1 by themselves
    takes = {}
    source = {a for _, args in m.calls for a, output in args if output and is_exception(a)}
    # an exception can get its value through another signal too, such as the one that a repair adds
    follow = {o for o in outputs if is_exception(o)} | {left for left, _ in m.assigns if is_exception(left)}
    todo = list(follow)
    while todo:
        left = todo.pop()
        for right in (r for name, r in m.assigns if name == left):
            for value in given_by(right):
                if value == "1":
                    source.add(left)
                else:
                    takes.setdefault(left, set()).add(value)
                    if value not in follow:
                        follow.add(value)
                        todo.append(value)
    reached = {o for o in outputs if is_exception(o)}
    todo = list(reached)
    while todo:
        for value in takes.get(todo.pop(), ()):
            if value not in reached:
                reached.add(value)
                todo.append(value)
    if lost := sorted(source - reached):
        found.append(f"LOST {m.name}: {len(lost)} of {len(source)} exceptions, for example {lost[0]}")
    for output in outputs:
        version = VERSION.match(output)
        if not version:
            continue
        base = version[1]
        other = [left for left, right in m.assigns if left != output and (v := VERSION.match(left)) and v[1] == base and re.search(rf"\b{output}\b", right)]
        for _, args in m.calls:  # a call that gets this version and gives the next one
            if any(a == output and not o for a, o in args) and base != EXCEPTION:
                other += [a for a, o in args if o and a != output and (v := VERSION.match(a)) and v[1] == base]
        order = [left for left, _ in m.assigns if (v := VERSION.match(left)) and v[1] == base]
        if not other and output in order and order[-1] != output:
            other = [order[-1]]
        if other:
            found.append(f"{'KIND' if base == KIND else 'EARLY'} {m.name}: the output is {output}, and {other[0]} comes later")
        elif not is_top and output not in given and not is_exception(output) and base != KIND:
            found.append(f"EARLY {m.name}: nothing gives the output {output}")
    return found


def main():
    arguments, top, bad = sys.argv[1:], "sail_toplevel", False
    if arguments[:1] == ["--top"]:
        top, arguments = arguments[1], arguments[2:]
    if not arguments:
        sys.exit(__doc__)
    for path in arguments:
        with open(path, encoding="utf-8") as f:
            text = f.read()
        try:
            found, number = faults(text, top)
        except Unknown as e:
            print(f"{path}: UNKNOWN TEXT {e}")
            bad = True
            continue
        serious = [line for line in found if not line.startswith("KIND")]
        bad = bad or bool(serious)
        print(f"{path}: {number} modules, {len(serious)} faults, {len(found) - len(serious)} outputs with the wrong kind of an exception")
        for line in serious:
            print("  " + line)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
