"""Serve the HTML5 build and index installed mods on every page load."""

import argparse
import functools
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import json
import os
from pathlib import Path
from urllib.parse import urlsplit


EXTENSIONS = {
    ".json", ".xml", ".txt", ".lua", ".lang", ".png", ".jpg", ".jpeg",
    ".webp", ".mp3", ".ogg", ".wav", ".mp4", ".webm",
}


class GameHandler(SimpleHTTPRequestHandler):
    def end_headers(self):
        path = urlsplit(self.path).path
        if path == "/servermods-index.json" or path.startswith("/servermods/"):
            self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def send_head(self):
        if urlsplit(self.path).path != "/servermods-index.json":
            return super().send_head()

        root = Path(self.directory)
        mods = root / "servermods"
        files = []
        if mods.is_dir() and not mods.is_symlink():
            for pack in mods.iterdir():
                metadata = pack / "pack.json"
                if pack.is_symlink() or not metadata.is_file() or metadata.is_symlink():
                    continue
                for directory, _, names in os.walk(pack):
                    for name in names:
                        asset = Path(directory) / name
                        if asset.suffix.lower() in EXTENSIONS and asset.is_file() and not asset.is_symlink():
                            files.append(asset.relative_to(root).as_posix())

        body = json.dumps(sorted(files)).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        return BytesIO(body)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bind", default="127.0.0.1", help="IPv4 address to listen on")
    parser.add_argument("--port", type=int, default=3000)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2] / "export/release/html5/bin"
    if not (root / "index.html").is_file():
        parser.error("Build HTML5 before starting the server.")
    handler = functools.partial(GameHandler, directory=root)
    with ThreadingHTTPServer((args.bind, args.port), handler) as server:
        print(f"Serving the game on {args.bind}:{server.server_port}", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
