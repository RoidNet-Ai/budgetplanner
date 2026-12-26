"""Is the ink at the bottom edge cut flat, or does it thin out?

A page longer than the screen always carries content at its bottom edge - that is
what a screenshot of a list looks like, and refusing it would refuse every
scrollable page. The defect is a line sliced through: a band of ink that is still
at full strength in the last row, cut flat by the edge. A flush ending either
stops well above the edge (blank surface) or thins out in its last row or two.

So the question is not "is there ink at the edge" but "how deep is the ink when
it stops". A sliced line keeps ink for tens of rows above the edge; a shadow, a
card border, a scrollbar thumb or the very top of a glyph dies within two.

Three outcomes, because a check that cannot tell a crash from a pass is worse
than no check:
    0  the edge thins out or is blank       - keep the frame
    1  full-strength ink cut flat           - refuse the frame, a decision
    2  the frame could not be judged        - refuse it as an error, not a decision

Reads the PNG with the standard library only. The first version imported PIL and
the capture runner does not have it, so every frame in the 12:16 run logged a
ModuleNotFoundError and the shell read the crash as "kept": sixteen frames
shipped past a check that never ran.
"""
import struct
import sys
import zlib

# Every threshold below carries the frames it was proved on, because a threshold
# with its proof beside it can be changed by someone who knows what it costs, and
# a threshold alone gets tuned until something passes.
#
#   ROWS 12 / DEPTH_SHARE 0.40 / DEPTH_ROWS 5 / RUNS 3, on the sixteen frames the
#   12:16 run shipped on 25 December plus eight cut points of seven_en_04_report:
#     refused  ten_en_02_budget   12 of 12 rows, 7 strokes - the word "Other" cut
#     refused  seven_en_02_budget 12 of 12 rows, 13 strokes - "Spent 0.00" cut
#     refused  seven_en_05_invoices 11 of 12 rows, 24 strokes - a card line cut
#     refused  slice_250 10 rows / 255 8 rows / 258 5 rows / 262 4 rows + strong
#     kept     ten_en_01_today     2 rows, 3 strokes, a two-row speck
#     kept     ten_ar_02_budget    9 rows, 2 strokes - a four-pixel hairline, i.e.
#              a scrollbar: deep but not glyphy, which is what RUNS is for
#     kept     ten_en_11_addexpense 3 rows, 5 strokes
#     kept     slice_266 and above - a one-row eight-pixel speck, not a line
#   At the boundary: a band one row shallower than DEPTH_ROWS is kept unless its
#   last row is still at half a strong peak, which is the slice_262 case; a band
#   one stroke short of RUNS is kept unless it is that deep and strong.
#
#   STRONG 0.02 / STRONG_SHARE 0.5: a row 2% inked is a line of the smallest card
#   title at 2560 px ("Other" peaks at 2.5%), while a hairline or a shadow stays
#   under 0.6%. Proved against ten_ar_02_budget (0.31%, kept) and ten_en_02_budget
#   (2.54%, refused) - the two frames that one measure alone gets wrong.
ROWS = 12          # how far above the edge the ink is followed
INK = 110          # luminance below this is ink, not card surface or page
FLOOR = 0.002      # less than this share of a row is not a line at all
DEPTH_SHARE = 0.4  # a row counts toward the band at this share of the peak
DEPTH_ROWS = 5     # this many rows deep at the edge is a cut, not a taper
STRONG = 0.02      # a row this inked is a line of text, not a speck or a shadow
STRONG_SHARE = 0.5 # ...and if the last row still carries this much of the peak,
                   # the line is cut even when the band above it is shallow
RUNS = 3           # a band of glyphs has separate strokes; a hairline has one


def read_png(path):
    """(width, height, rows) for an 8-bit non-interlaced PNG, greyscale values."""
    with open(path, 'rb') as fh:
        data = fh.read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('not a PNG')
    pos, idat, hdr = 8, [], None
    while pos < len(data):
        (length,) = struct.unpack('>I', data[pos:pos + 4])
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'IHDR':
            hdr = struct.unpack('>IIBBBBB', body)
        elif kind == b'IDAT':
            idat.append(body)
        elif kind == b'IEND':
            break
    if hdr is None:
        raise ValueError('no IHDR')
    w, h, depth, colour, _comp, _filt, interlace = hdr
    if depth != 8 or interlace != 0 or colour not in (0, 2, 4, 6):
        raise ValueError('unsupported PNG: depth %d colour %d interlace %d'
                         % (depth, colour, interlace))
    channels = {0: 1, 2: 3, 4: 2, 6: 4}[colour]
    raw = zlib.decompress(b''.join(idat))
    stride = w * channels
    out = []
    prev = bytearray(stride)
    i = 0
    for _y in range(h):
        ftype = raw[i]
        i += 1
        line = bytearray(raw[i:i + stride])
        i += stride
        if ftype == 1:                       # Sub
            for x in range(channels, stride):
                line[x] = (line[x] + line[x - channels]) & 0xFF
        elif ftype == 2:                     # Up
            for x in range(stride):
                line[x] = (line[x] + prev[x]) & 0xFF
        elif ftype == 3:                     # Average
            for x in range(stride):
                left = line[x - channels] if x >= channels else 0
                line[x] = (line[x] + ((left + prev[x]) >> 1)) & 0xFF
        elif ftype == 4:                     # Paeth
            for x in range(stride):
                a = line[x - channels] if x >= channels else 0
                b = prev[x]
                c = prev[x - channels] if x >= channels else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[x] = (line[x] + pr) & 0xFF
        elif ftype != 0:
            raise ValueError('bad filter type %d on row %d' % (ftype, _y))
        prev = line
        out.append(line)
    return w, h, channels, out


def grey(line, channels):
    """Luminance of one scanline, as a list."""
    if channels == 1 or channels == 2:
        return line[0::channels]
    return [int(0.299 * line[x] + 0.587 * line[x + 1] + 0.114 * line[x + 2])
            for x in range(0, len(line), channels)]


def runs_in(row):
    """How many separate strokes of ink a row carries."""
    n, prev = 0, -99
    for x in row:
        if x != prev + 1:
            n += 1
        prev = x
    return n


def judge(path, rows=ROWS):
    w, h, channels, lines = read_png(path)
    fracs, strokes = [], []
    for k in range(min(rows, h)):
        g = grey(lines[h - 1 - k], channels)
        dark = [x for x, v in enumerate(g) if v < INK]
        fracs.append(len(dark) / float(w))
        strokes.append(runs_in(dark))
    peak = max(fracs)
    last = fracs[0]
    if peak < FLOOR:
        return 0, 'blank at the edge (peak %.4f of a row)' % peak
    band = [k for k in range(len(fracs)) if fracs[k] >= DEPTH_SHARE * peak]
    deep = len(band) >= DEPTH_ROWS
    glyphy = sorted(strokes[k] for k in band)[len(band) // 2] >= RUNS
    strong = peak >= STRONG and last >= STRONG_SHARE * peak
    detail = ('%d of the last %d rows carry it, in %d strokes, the last row at '
              '%.4f of the peak %.4f'
              % (len(band), len(fracs),
                 sorted(strokes[k] for k in band)[len(band) // 2], last, peak))
    # A cut is a band of glyphs deep enough to read as a line, or a strong line
    # whose last row is still at full strength. Depth alone called a four-pixel
    # hairline a cut; strength alone called a speck a cut, because a speck is
    # 100% of its own tiny peak.
    if deep and glyphy:
        return 1, 'ink cut flat at the edge: ' + detail
    if strong:
        return 1, 'ink cut flat at the edge (a strong line, cut shallow): ' + detail
    return 0, 'the ink thins out at the edge: ' + detail


def main(argv):
    if len(argv) != 2:
        sys.stderr.write('usage: edge_thin.py FRAME.png\n')
        return 2
    try:
        code, why = judge(argv[1])
    except Exception as exc:                 # noqa: BLE001 - reported, not raised
        sys.stdout.write('could not judge the bottom edge: %s: %s\n'
                         % (type(exc).__name__, exc))
        return 2
    sys.stdout.write(why + '\n')
    return code


if __name__ == '__main__':
    sys.exit(main(sys.argv))
