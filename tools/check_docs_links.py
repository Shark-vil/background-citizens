from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, unquote, urljoin, urlsplit


SITE_URL = "https://shark-vil.github.io/background-citizens/"
SITE = urlsplit(SITE_URL)
BUILD = Path(__file__).resolve().parents[1] / "docs" / ".vitepress" / "dist"


class Page(HTMLParser):
    def __init__(self, file):
        super().__init__()
        self.anchors = set()
        self.links = set()
        self.feed(file.read_text(encoding="utf-8"))

    def handle_starttag(self, tag, attributes):
        attributes = dict(attributes)
        if attributes.get("id"):
            self.anchors.add(attributes["id"])
        if tag == "a" and attributes.get("href"):
            self.links.add(attributes["href"])


def main():
    files = {file.relative_to(BUILD).as_posix() for file in BUILD.rglob("*") if file.is_file()}
    pages = {path: Page(BUILD / path) for path in sorted(files) if path.endswith(".html")}
    if not {"index.html", "ru/index.html"} <= pages.keys():
        raise SystemExit("English or Russian build is missing. Run npm run docs:build first.")

    broken = []
    for source, page in pages.items():
        for href in sorted(page.links):
            target = urlsplit(urljoin(SITE_URL + quote(source), href))
            if target.netloc != SITE.netloc or not target.path.startswith(SITE.path):
                continue
            path = unquote(target.path.removeprefix(SITE.path))
            if not path or path.endswith("/"):
                path += "index.html"
            anchor = unquote(target.fragment)
            if path not in files or (path in pages and anchor and anchor not in pages[path].anchors):
                broken.append(f"{source} → {href}")

    if broken:
        raise SystemExit("Broken documentation links or anchors:\n" + "\n".join(broken))
    print(f"Checked internal links and anchors on {len(pages)} HTML pages.")


if __name__ == "__main__":
    main()
