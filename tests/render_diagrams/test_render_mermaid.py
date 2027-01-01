"""script/render_mermaid.py (sparc-1iq): where it reads and writes, and what it draws.

The browser is a fake, so these run without Chromium: what is under test is the
script's own logic. The real drawing is proven by the committed SVGs and
spec/lib/diagram_manifest_spec.rb.

    uv run --project tests/ui-smoke --extra coverage pytest tests/render_diagrams
"""

import hashlib
import importlib.util
import json
import re
import runpy
import sys
import types
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[2] / "script" / "render_mermaid.py"
SPEC = importlib.util.spec_from_file_location("render_mermaid", SCRIPT)
render_mermaid = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(render_mermaid)

MERMAID_JS = "window.mermaid = {};"
FONT = 'system-ui, "Segoe UI", sans-serif'


class FakePage:
    def __init__(self, log):
        self.log = log

    def set_content(self, html):
        self.log.append(("set_content", html))

    def add_script_tag(self, content):
        self.log.append(("add_script_tag", content))

    def evaluate(self, expression, arg):
        self.log.append(("evaluate", expression, arg))
        if expression == render_mermaid.RENDER:
            name, text = arg
            return f"<svg id=\"{name}\">{text}</svg>"
        return None


class FakeBrowser:
    def __init__(self, log):
        self.log = log

    def new_page(self):
        return FakePage(self.log)

    def close(self):
        self.log.append(("close",))


class FakePlaywright:
    def __init__(self, log):
        self.log = log
        self.chromium = self

    def launch(self):
        self.log.append(("launch",))
        return FakeBrowser(self.log)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.log.append(("exit",))
        return False


def fake_playwright(log):
    return lambda: FakePlaywright(log)


class BrokenPage(FakePage):
    """Mermaid refuses the second diagram, as it does a syntax error."""

    def evaluate(self, expression, arg):
        if expression == render_mermaid.RENDER and arg[0] == "two":
            self.log.append(("evaluate", expression, arg))
            raise RuntimeError("Parse error on line 1")
        return super().evaluate(expression, arg)


class BrokenBrowser(FakeBrowser):
    def new_page(self):
        return BrokenPage(self.log)


class BrokenPlaywright(FakePlaywright):
    def launch(self):
        self.log.append(("launch",))
        return BrokenBrowser(self.log)


def lay_out(root, diagrams, mermaid_js=MERMAID_JS, sha=None):
    work = root / "tmp" / "diagrams"
    work.mkdir(parents=True)
    (work / "mermaid.min.js").write_text(mermaid_js, encoding="utf-8")
    jobs = {
        "config": {"theme": "base"},
        "font_family": FONT,
        "mermaid_sha256": sha or hashlib.sha256(MERMAID_JS.encode()).hexdigest(),
        "diagrams": diagrams,
    }
    (work / "jobs.json").write_text(json.dumps(jobs), encoding="utf-8")
    return root / "app" / "assets" / "images" / "diagrams"


class TestOutputPath:
    @pytest.mark.parametrize("name", ["oscal-overview", "guide-poam-1", "a", "x9"])
    def test_a_diagram_name_maps_to_its_svg(self, tmp_path, name):
        assert render_mermaid.output_path(name, tmp_path) == tmp_path.resolve() / f"{name}.svg"

    @pytest.mark.parametrize(
        "name",
        [
            "", "../escape", "a/b", "/etc/passwd", "Guide", "x.svg",
            "-x", "x-", "a--b", "a b", "a\nb", 7, None,
        ],
    )
    def test_anything_else_is_refused(self, tmp_path, name):
        with pytest.raises(ValueError, match="diagram name"):
            render_mermaid.output_path(name, tmp_path)

    def test_the_folder_check_holds_even_if_the_name_rule_is_loosened(self, tmp_path, monkeypatch):
        monkeypatch.setattr(render_mermaid, "NAME", re.compile(r".+"))

        with pytest.raises(ValueError, match="leaves"):
            render_mermaid.output_path("../escape", tmp_path)


def test_page_html_names_the_font():
    assert render_mermaid.page_html(FONT) == (
        "<!doctype html><html><head><style>body { font-family: "
        + FONT
        + "; }</style></head><body></body></html>"
    )


def test_page_html_refuses_a_font_that_could_close_the_style():
    with pytest.raises(ValueError, match="font_family"):
        render_mermaid.page_html("serif; } </style><script>x()</script>")


class TestRender:
    def test_draws_each_diagram_into_its_svg(self, tmp_path, capsys):
        diagrams = [{"name": "one", "text": "graph TD; A"}, {"name": "two", "text": "graph LR; B"}]
        out_dir = lay_out(tmp_path, diagrams)
        log = []

        render_mermaid.main(tmp_path, fake_playwright(log))

        one = (out_dir / "one.svg").read_text(encoding="utf-8")
        two = (out_dir / "two.svg").read_text(encoding="utf-8")
        assert one == '<svg id="one">graph TD; A</svg>\n'
        assert two == '<svg id="two">graph LR; B</svg>\n'
        assert capsys.readouterr().out == "drew one\ndrew two\n"
        assert log[0] == ("launch",)
        assert log[1] == ("set_content", render_mermaid.page_html(FONT))
        assert log[2] == ("add_script_tag", MERMAID_JS)
        assert log[3] == ("evaluate", "config => mermaid.initialize(config)", {"theme": "base"})
        assert log[-2:] == [("close",), ("exit",)]

    def test_uses_playwright_when_no_browser_is_given(self, tmp_path, monkeypatch):
        out_dir = lay_out(tmp_path, [{"name": "one", "text": "A"}])
        log = []
        fake = types.ModuleType("playwright.sync_api")
        fake.sync_playwright = fake_playwright(log)
        monkeypatch.setitem(sys.modules, "playwright.sync_api", fake)

        render_mermaid.main(tmp_path)

        assert log[0] == ("launch",)
        assert (out_dir / "one.svg").read_text(encoding="utf-8") == '<svg id="one">A</svg>\n'

    def test_refuses_mermaid_whose_sha256_is_not_the_pinned_one(self, tmp_path):
        out_dir = lay_out(tmp_path, [{"name": "one", "text": "graph TD; A"}], sha="0" * 64)
        log = []

        with pytest.raises(SystemExit, match="sha256"):
            render_mermaid.main(tmp_path, fake_playwright(log))

        assert log == []
        assert not out_dir.exists()

    def test_a_bad_name_stops_it_before_anything_is_drawn(self, tmp_path):
        diagrams = [{"name": "fine", "text": "A"}, {"name": "../../escape", "text": "B"}]
        out_dir = lay_out(tmp_path, diagrams)
        log = []

        with pytest.raises(ValueError, match="diagram name"):
            render_mermaid.main(tmp_path, fake_playwright(log))

        assert log == []
        assert not out_dir.exists()
        assert not (tmp_path / "escape.svg").exists()

    def test_a_diagram_that_fails_to_draw_writes_nothing_and_closes_the_browser(self, tmp_path):
        diagrams = [{"name": "one", "text": "A"}, {"name": "two", "text": "bad"}]
        out_dir = lay_out(tmp_path, diagrams)
        log = []

        with pytest.raises(RuntimeError, match="Parse error"):
            render_mermaid.main(tmp_path, lambda: BrokenPlaywright(log))

        assert log[-2:] == [("close",), ("exit",)]
        assert not out_dir.exists()

    def test_the_output_folder_may_not_be_redirected_inside_the_root(self, tmp_path):
        lay_out(tmp_path, [{"name": "one", "text": "A"}])
        assets = tmp_path / "app" / "assets" / "images"
        assets.mkdir(parents=True)
        elsewhere = tmp_path / "config"
        elsewhere.mkdir()
        (assets / "diagrams").symlink_to(elsewhere, target_is_directory=True)
        log = []

        with pytest.raises(SystemExit, match="resolves to"):
            render_mermaid.main(tmp_path, fake_playwright(log))

        assert log == []
        assert list(elsewhere.iterdir()) == []

    def test_the_output_folder_must_be_inside_the_root(self, tmp_path):
        lay_out(tmp_path, [{"name": "one", "text": "A"}])
        assets = tmp_path / "app" / "assets" / "images"
        assets.mkdir(parents=True)
        outside = tmp_path.parent / f"{tmp_path.name}-outside"
        outside.mkdir()
        (assets / "diagrams").symlink_to(outside, target_is_directory=True)
        log = []

        with pytest.raises(SystemExit, match="resolves to"):
            render_mermaid.main(tmp_path, fake_playwright(log))

        assert log == []
        assert list(outside.iterdir()) == []


def test_run_as_a_script_it_takes_no_arguments(monkeypatch, capsys):
    monkeypatch.setattr(sys, "argv", [str(SCRIPT), "tmp/diagrams/jobs.json"])

    with pytest.raises(SystemExit) as stopped:
        runpy.run_path(str(SCRIPT), run_name="__main__")

    assert stopped.value.code == 2
    assert "takes no arguments" in capsys.readouterr().err
