"""Build the optional, single-file browser companion. It contains no native bridge or iOS storage."""
from pathlib import Path
import base64
import sys

resources = Path(__file__).resolve().parent.parent / "Reelway.swiftpm" / "Resources"
def url(name, kind):
    return 'data:' + kind + ';base64,' + base64.b64encode((resources/name).read_bytes()).decode()
html = (resources/'Reelway.html').read_text()
js = (resources/'Reelway.js').read_text()
css = (resources/'Reelway.css').read_text()
assert '</script' not in js
html = html.replace('<link rel="stylesheet" href="Reelway.css">', '<style>\n'+css+'\n</style>')
html = html.replace('<script src="Reelway.js"></script>', '<script>\n'+js+'\n</script>')
html = html.replace('Alpine.jpg', url('Alpine.jpg','image/jpeg')).replace('Crossing.mp4',url('Crossing.mp4','video/mp4'))
dest = Path(sys.argv[1] if len(sys.argv)>1 else 'Reelway-Preview.html')
dest.write_text(html)
print(dest, dest.stat().st_size)
