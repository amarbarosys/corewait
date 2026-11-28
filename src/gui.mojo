# corewait-gui show OUT [--top N] [--fn SYMBOL] [--k K] [--hashes H]: the show tables in an imkit window; `corewait show
# OUT --gui` starts it with the same arguments. Close the window to exit. Needs a GPU, and -I ../mojo-libs/libs/imkit/src at build.
from std.collections import List
from std.os import getenv
from std.os.path import exists
from max.gpu.host import DeviceContext
from imkit.draw import UW, UH, rgba
from imkit.font import Font
from imkit.layer import Layer
from imkit.theme import amarbaro
from imkit.ui import Ui
from imkit.window import Window
from corewait import NC, Analysis, analyze, cause_cycles, cause_of, cname, energy_line, fail, hexs, hot, parse, pct, select, summary

comptime HALF = UW // 2
comptime FW = Float32(UW)
comptime FH = Float32(UH)
comptime FHALF = Float32(HALF)


def font_path() -> String:
    var jb = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Medium.ttf"
    return getenv("IMKIT_FONT", jb if exists(jb) else "/usr/share/fonts/TTF/Roboto-Medium.ttf")


def backdrop() -> List[UInt32]:
    """The amarbaro page: bg #080B10 with an olive dot grid (2 x 2 px every 24 px, offset 12)."""
    var bg = List[UInt32](length=UW * UH, fill=rgba(8, 11, 16, 255))
    for y in range(12, UH, 24):
        for x in range(12, UW, 24):
            for d in range(4):
                bg[(y + d // 2) * UW + x + d % 2] = rgba(35, 40, 28, 255)
    return bg^


def wrap(mut u: Ui, s: String, w: Float32) -> List[String]:
    """s cut at spaces into lines that fit w px (a word longer than w stays whole)."""
    var out = List[String]()
    var rest = s
    while u.tw(rest, 0) > w:
        var cut = 0
        var p = rest.as_bytes()
        for i in range(len(p)):
            if p[i] == 32:
                if u.tw(rest[byte=0:i], 0) > w:
                    break
                cut = i
        if cut == 0:
            break
        out.append(String(rest[byte=0:cut]))
        var tail = String(rest[byte=cut + 1:])
        rest = tail^
    out.append(rest)
    return out^


def seg(mut u: Ui, x: Float32, y: Float32, s: Float32, a: Float32, b: Float32, c: Float32, d: Float32, w: Float32, col: UInt32):
    # brand symbol units (512 viewBox, translate(-88.83 -21.82) scale(1.347)), its bounding box moved to (x, y)
    u.line(x + (1.347 * a - 219.83) * s, y + (1.347 * b - 61.82) * s, x + (1.347 * c - 219.83) * s, y + (1.347 * d - 61.82) * s, w * 1.347 * s, col)


def mark(mut u: Ui, x: Float32, y: Float32, h: Float32):
    """The amarbaro symbol, h px tall, top left at (x, y): roots, crown, seed."""
    var s = h / 440.0
    var root = rgba(111, 151, 146, 255)
    var crown = rgba(42, 176, 160, 255)
    seg(u, x, y, s, 256, 250, 256, 290, 19, root)
    seg(u, x, y, s, 256, 290, 327.9, 325.1, 14, root)
    seg(u, x, y, s, 256, 290, 256, 370, 14, root)
    seg(u, x, y, s, 256, 290, 184.1, 325.1, 14, root)
    seg(u, x, y, s, 256, 250, 256, 172, 30, crown)
    seg(u, x, y, s, 256, 172, 166.8, 85.9, 25, crown)
    seg(u, x, y, s, 256, 172, 256, 48, 25, crown)
    seg(u, x, y, s, 256, 172, 345.2, 85.9, 25, crown)
    var cx = x + (1.347 * 256 - 219.83) * s
    var cy = y + (1.347 * 250 - 61.82) * s
    var r = 46 * 1.347 * s
    u.rect(cx - r, cy - r, cx + r, cy + r, r, rgba(159, 240, 224, 255))


def main() raises:
    var o = parse()
    if o.cmd != "show" or len(o.pos) < 1:
        fail("usage", "corewait-gui show OUT [--top N] [--fn SYMBOL] [--k K] [--hashes H]")
    gui(analyze(o.pos[0], o.k), o.pos[0], o.func, o.top, o.hashes)


def gui(an: Analysis, path: String, func: String, top: Int, hashes: Int) raises:
    """The show tables in an imkit window: the run line and energy, the cause shares as bars, the hottest rows. Close to exit."""
    var sel = select(an, func)
    var by_cause = cause_cycles(an, sel)
    var total = by_cause[NC]
    if total == 0:
        fail("show", "no samples in the selected functions" + (" (--fn " + func + ")" if func.byte_length() > 0 else String("")))
    # every string is built here: the frame loop allocates nothing between begin() and finish()
    var head = List[String]()
    head.append(summary(an))
    var el = energy_line(an, hashes)
    if el.byte_length() > 0:
        head.append(el)
    var names = List[String]()
    var shares = List[String]()
    for c in range(NC):
        names.append(cname(c))
        shares.append(pct(by_cause[c], total))
    var cells = List[String]()  # per hot row: addr, cyc%, cycles, cause, instruction
    var cause = List[Int]()
    for ri in hot(an, sel, top):
        ref r = an.ins[ri]
        var ci = cause_of(an, ri)
        cells.append(hexs(r.addr))
        cells.append(pct(r.cyc, total))
        cells.append(String(r.cyc))
        cells.append(cname(ci))
        cells.append(String(r.text[byte=0:min(60, r.text.byte_length())]))
        cause.append(ci)
    var u = Ui(Font(font_path(),[13, 16, 22]))
    u.set_theme(amarbaro())
    var ctx = DeviceContext()
    var layer = Layer(ctx, u)
    var win = Window("corewait " + path, UW, UH, UW, UH, app_id="corewait")
    var bg = backdrop()
    var rows = List[String]()  # the head lines wrapped to the top panel
    for h in head:
        var parts = wrap(u, h, FW - 72)
        for l in parts:
            rows.append(l)
    var colors = List[UInt32]()  # by cause: mem, fe, dep, branch, busy
    for c in [u.theme.warn, u.theme.accent, u.theme.bad, u.theme.good, u.theme.muted]:
        colors.append(c)
    var bw = Float32(HALF - 56 - 70)  # bar: label 64, percent after it
    var cx = Float32(HALF + 24)
    while True:
        var inp = win.poll()
        if inp.quit:
            break
        u.begin(inp)
        u.panel(16, 16, FW - 16, 128, "")
        mark(u, 32, 26, 20)
        _ = u.text(56, 28, "corewait show", 1, u.theme.text)
        for i in range(len(rows)):
            _ = u.text(32, Float32(56 + 18 * i), rows[i], 0, u.theme.text)
        u.panel(16, 144, FHALF - 8, FH - 16, "cause share")
        for c in range(NC):
            var y0 = u.y
            u.bar(names[c], Float32(by_cause[c]) / Float32(total), colors[c], bw)
            _ = u.text(u.x + bw + 8, y0, shares[c], 0, u.theme.text)
        u.panel(FHALF + 8, 144, FW - 16, FH - 16, "hottest rows")
        u.clip(FHALF + 8, 144, FW - 24, FH - 16)  # a branch row names a long symbol (364 px vs 252): cut 8 px inside the border
        _ = u.text(cx, 184, "addr", 0, u.theme.muted)
        _ = u.text(cx + 60, 184, "cyc%", 0, u.theme.muted)
        _ = u.text(cx + 120, 184, "cycles", 0, u.theme.muted)
        _ = u.text(cx + 220, 184, "cause", 0, u.theme.muted)
        _ = u.text(cx + 290, 184, "instruction", 0, u.theme.muted)
        for i in range(min(len(cause), 22)):  # 22 rows fit the panel
            var y = 206 + 22 * Float32(i)
            _ = u.text(cx, y, cells[5 * i], 0, u.theme.text)
            _ = u.text(cx + 60, y, cells[5 * i + 1], 0, u.theme.text)
            _ = u.text(cx + 120, y, cells[5 * i + 2], 0, u.theme.text)
            _ = u.text(cx + 220, y, cells[5 * i + 3], 0, colors[cause[i]])
            _ = u.text(cx + 290, y, cells[5 * i + 4], 0, u.theme.text)
        u.unclip()
        u.finish()
        layer.render(u)
        win.present(Int(bg.unsafe_ptr()), Int(layer.pixels.unsafe_ptr()))


