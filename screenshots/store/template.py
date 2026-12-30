"""One store screenshot in Pixelmator Pro: background, caption, framed screenshot. Leaves a layered .pxd and a PNG."""
import os, subprocess, sys
sys.path.insert(0, os.path.expanduser("~/Documents/Code/turing/scripts/pixelmator"))
sys.dont_write_bytecode = True
import pxm
from pxm_spec import as_string, parse_color
W, H, SW, TOP, R = 1320, 2868, 1090, 600, 96
FONT = "HelveticaNeue-Bold"

def frame(src, dst):
    h = round(2868 * SW / 1320)
    subprocess.run(["magick", src, "-resize", f"{SW}x{h}!", "(", "+clone", "-alpha", "extract", "-fill", "black", "-colorize", "100",
                    "-fill", "white", "-draw", f"roundrectangle 0,0 {SW-1},{h-1} {R},{R}", ")", "-alpha", "off",
                    "-compose", "CopyOpacity", "-composite", dst], check=True)

def build(src, caption, color, out, size=124):
    framed = out + ".frame.png"; frame(src, framed)
    c = "{%d, %d, %d}" % parse_color(color)
    lines = caption.split("\n")
    text = []
    for i, line in enumerate(lines):      # one layer per line, so each is centred by its own measured width
        text.append(f'''
      set T to make new text layer at the beginning of layers with properties {{text content:{as_string(line)}}}
      tell text content of T
        set its font to "{FONT}"
        set its size to {size}
        set its color to {{65535, 65535, 65535}}
      end tell
      set name of T to "Caption {i+1}"
      set position of T to {{({W} - (width of T)) / 2, {TOP} / 2 + ({i} - {len(lines)} / 2) * {round(size*1.15)}}}
      set out to out & (font of text content of T) & tab & (width of T) & tab & (height of T) & tab & (item 1 of (get position of T)) & linefeed''')
    s = f'''with timeout of 120 seconds
tell application "Pixelmator Pro"
  set d to make new document with properties {{width:{W}, height:{H}}}
  set out to ""
  try
    tell d
      set B to make new rectangle shape layer at the beginning of layers with properties {{position:{{0, 0}}, width:{W}, height:{H}}}
      set fill color of styles of B to {c}
      set name of B to "Background"
      delete last layer
      set P to make new rounded rectangle shape layer at the beginning of layers with properties {{position:{{{(W-SW)//2-10}, {TOP-10}}}, width:{SW+20}, height:{round(2868*SW/1320)+20}, corner radius:{R+10}}}
      set fill color of styles of P to {{65535, 65535, 65535}}
      set name of P to "Frame"
      set S to make new image layer at the beginning of layers with properties {{file:(POSIX file {as_string(framed)}), preserve transparency:true}}
      set position of S to {{{(W-SW)//2}, {TOP}}}
      set name of S to "Screenshot"
      set out to out & "shot" & tab & (width of S) & tab & (height of S) & linefeed{"".join(text)}
    end tell
    export d to (POSIX file {as_string(out + ".png")}) as PNG
    export d to (POSIX file {as_string(out + ".pxd")}) as Pixelmator Pro
  on error m number n
    close d saving no
    error m number n
  end try
  close d saving no
  return out
end tell
end timeout'''
    with pxm.build_lock('store shots', wait=True):
        r = pxm.run_applescript(s, timeout=60)
    os.remove(framed)
    return r

if __name__ == "__main__":
    print(build(sys.argv[1], sys.argv[2].replace("\\n", "\n"), sys.argv[3], sys.argv[4]))
