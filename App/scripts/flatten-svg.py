#!/usr/bin/env python3
"""Flattens an SVG card for Apple's renderer: replaces every <use href="#symbol" x y width height>
with a <g transform="matrix(...)"> holding a copy of the symbol's contents, scaled from the
symbol's viewBox into the use's box (honouring preserveAspectRatio "none" and "xMinYMid"), and
drops the <symbol> definitions. Apple's SVG renderer (CoreSVG, used for asset catalogs) places
and scales symbol instances wrongly; browsers don't. Usage: flatten-svg.py <in.svg> <out.svg>
"""
import copy
import sys
import xml.etree.ElementTree as ET

SVG = "http://www.w3.org/2000/svg"
XLINK = "http://www.w3.org/1999/xlink"
ET.register_namespace("", SVG)
ET.register_namespace("xlink", XLINK)
HREF = (f"{{{XLINK}}}href", "href")
GEOMETRY = {"x", "y", "width", "height", f"{{{XLINK}}}href", "href"}


def num(v, default=0.0):
    return float(v) if v is not None else default


def flatten(src, dst):
    tree = ET.parse(src)
    root = tree.getroot()
    symbols = {s.get("id"): s for s in root.iter(f"{{{SVG}}}symbol")}

    def expand(parent):
        for i, child in enumerate(list(parent)):
            if child.tag == f"{{{SVG}}}use":
                ref = next((child.get(h) for h in HREF if child.get(h)), None)
                sym = symbols.get(ref.lstrip("#")) if ref else None
                if sym is None:
                    continue
                vx, vy, vw, vh = map(float, sym.get("viewBox").split())
                x, y = num(child.get("x")), num(child.get("y"))
                w, h = num(child.get("width"), vw), num(child.get("height"), vh)
                if sym.get("preserveAspectRatio", "xMidYMid") == "none":
                    sx, sy = w / vw, h / vh
                    tx, ty = x - vx * sx, y - vy * sy
                else:  # xMinYMid meet: uniform scale, left-aligned, centred vertically
                    s = min(w / vw, h / vh)
                    sx = sy = s
                    tx = x - vx * s
                    ty = y + (h - vh * s) / 2 - vy * s
                g = ET.Element(f"{{{SVG}}}g")
                for k, v in child.attrib.items():   # presentation attributes carry over
                    if k not in GEOMETRY:
                        g.set(k, v)
                # The use's own transform (e.g. rotate(180) for a court card's lower half) applies
                # outside the viewport placement.
                place = f"matrix({sx:.6g} 0 0 {sy:.6g} {tx:.6g} {ty:.6g})"
                own = child.get("transform")
                g.set("transform", f"{own} {place}" if own else place)
                for part in sym:
                    g.append(copy.deepcopy(part))
                expand(g)                            # symbols may use other symbols
                parent.remove(child)
                parent.insert(i, g)
            else:
                expand(child)

    expand(root)
    for defs in root.iter(f"{{{SVG}}}defs"):
        for sym in list(defs.findall(f"{{{SVG}}}symbol")):
            defs.remove(sym)
    tree.write(dst, xml_declaration=True, encoding="UTF-8")


if __name__ == "__main__":
    flatten(sys.argv[1], sys.argv[2])
