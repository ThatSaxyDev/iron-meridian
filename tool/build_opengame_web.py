"""Build a self-contained Flutter web release for OpenGame."""

from pathlib import Path
import re
import subprocess


def main():
    project = Path(__file__).resolve().parents[1]
    subprocess.run(
        ["flutter", "build", "web", "--no-web-resources-cdn"],
        cwd=project,
        check=True,
    )

    export = project / "build" / "web"
    index = export / "index.html"
    html = index.read_text(encoding="utf-8")
    # OpenGame serves the export at its own origin root and blocks <base>.
    index.write_text(html.replace('  <base href="/">\n', "", 1), encoding="utf-8")

    bootstrap = (export / "flutter_bootstrap.js").read_text(encoding="utf-8")
    targets = set(re.findall(r'"compileTarget"\s*:\s*"([^"]+)"', bootstrap))
    if targets != {"dart2js"}:
        return

    # Flutter also copies its Wasm-build renderers into JavaScript exports.
    # Keep all CanvasKit browser variants and omit runtime-unneeded symbols.
    renderer_files = export / "canvaskit"
    for pattern in ("skwasm*", "wimp*", "**/*.js.symbols"):
        for path in renderer_files.glob(pattern):
            if path.is_file():
                path.unlink()


if __name__ == "__main__":
    main()
