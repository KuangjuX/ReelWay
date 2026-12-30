"""Run the Mac WebKit test against a temporary, loopback-only HLS source."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from threading import Event, Thread


class Origin(SimpleHTTPRequestHandler):
    offline = Event()

    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path == '/offline':
            self.offline.set()
            self.send_response(204)
            self.end_headers()
        elif self.offline.is_set():
            self.send_error(503)
        else:
            super().do_GET()


def main():
    root = Path(__file__).resolve().parent.parent
    with TemporaryDirectory() as temp:
        subprocess.run([
            'ffmpeg', '-loglevel', 'error', '-i', root / 'Reelway.swiftpm/Resources/Crossing.mp4',
            '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo', '-c:v', 'copy', '-c:a', 'aac',
            '-shortest', '-hls_list_size', '0', '-hls_time', '3', '-hls_playlist_type', 'vod',
            'sample.m3u8'
        ], cwd=temp, check=True)
        Path(temp, 'master.m3u8').write_text(
            '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1500000\nsample.m3u8\n'
        )
        with ThreadingHTTPServer(('127.0.0.1', 0), partial(Origin, directory=temp)) as server:
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            origin = f'http://127.0.0.1:{server.server_port}'
            try:
                subprocess.run(['bash', 'Checks/check-webkit.sh'], cwd=root, check=True,
                               env=dict(os.environ, REELWAY_TEST_PLAYLIST=origin + '/master.m3u8'))
                if not Origin.offline.is_set():
                    raise RuntimeError('Offline playback was not exercised')
            finally:
                server.shutdown()
                thread.join()


if __name__ == '__main__':
    main()
