"""Exercise the working tree without depending on a published tag."""
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse
import hashlib
import json
from itertools import product
import os
import shutil
import subprocess
from xml.etree import ElementTree
from zipfile import ZipFile

parser = argparse.ArgumentParser()
parser.add_argument("--upgrades", action="store_true", help="Exercise independent Copier updates and rollback")
parser.add_argument("--base", type=Path, help="Trusted Finite Labs template checkout")
parser.add_argument("--consumer", type=Path, help="Run consumer adapter tests against the full render")
parser.add_argument("--ha", type=Path, help="Check classified taps with the HA gesture contract")
parser.add_argument("--packages", action="store_true", help="Package both consumer fixtures in fresh renders")
args = parser.parse_args()
if args.packages and not (args.consumer and args.ha):
    parser.error("--packages requires --consumer and --ha")
if (args.consumer or args.ha or args.upgrades) and not args.base:
    parser.error("consumer checks require --base")
lua = dict(os.environ, LUA_PATH="test/?.lua;src/?.lua;vendor/?.lua;;")


def files(folder):
    return {p.relative_to(folder): hashlib.sha256(p.read_bytes()).digest()
            for p in folder.rglob("*") if p.is_file() and ".git" not in p.relative_to(folder).parts}


PIN = "32dc30e361657b08c4da09d36cd68bbfb91210bd"  # Finite Labs v0.10.30


def copy_base(dest, revision, embedded="", modules="light ui blind"):
    subprocess.run(["uvx", "copier", "copy", "--quiet", "--trust", "--defaults",
                    "--vcs-ref", revision, "-d", "project_name=example-extension",
                    "-d", "github_org=example", "-d", "repo_visibility=private",
                    "-d", "readme_driver_slug=root", "-d", f"vendor_modules={modules}",
                    "-d", f"embedded_drivers={embedded}", args.base.resolve(), dest], check=True)


def options(choices):
    return [arg for name, enabled in choices.items() for arg in ("-d", f"{name}={enabled}")]


def git(folder, *cmd):
    # Disposable fixtures only. Never use the caller's repository or hooks.
    subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=test@example.invalid",
                    "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false",
                    "-c", "tag.gpgSign=false", *cmd], cwd=folder, check=True)


def snapshot(folder, label):
    git(folder, "add", "-f", ".")
    git(folder, "commit", "-qm", label)


def upgrades(source, tmp):
    # Simulate an older extension with a changed required module.
    endpoint = source / "template/src/extend/endpoint.lua"
    original = endpoint.read_bytes()
    git(source, "init", "-q")
    for version, content in [("v1", b"-- Previous fixture\n" + original), ("v2", original)]:
        endpoint.write_bytes(content)
        snapshot(source, version)
        git(source, "tag", version)

    def fresh(dest, base, extension):
        dest.mkdir()
        copy_base(dest, base)
        choices = dict.fromkeys(manifest, extension == "v1")
        subprocess.run(["uvx", "copier", "copy", "--defaults", "--quiet", "-r", extension,
                        *options(choices), source, dest], check=True)
        (dest / "src/adapter.lua").write_text("return {}\n")
        return files(dest)

    versions = {"base": PIN, "extend": "v2"}
    expected = fresh(tmp / "expected", PIN, "v2")
    for first, second in (("base", "extend"), ("extend", "base")):
        dest = tmp / first
        before = fresh(dest, "v0.10.18", "v1")
        git(dest, "init", "-q")
        snapshot(dest, "before")
        for name in (first, second):
            old = files(dest)
            extra = (["-a", ".copier-answers-extend.yml", *options(dict.fromkeys(manifest, False))]
                     if name == "extend" else ["--trust"])
            subprocess.run(["uvx", "copier", "update", "--defaults", "--quiet", "-r",
                            versions[name], *extra, dest], check=True)
            new = files(dest)
            for path in old.keys() | new.keys():
                relative = path.as_posix()
                extension = relative.startswith(("resources/extend/", "src/extend/", "test/extend/", "test/extend.test.mjs", ".copier-answers-extend.yml"))
                if extension != (name == "extend"):
                    assert old.get(path) == new.get(path), relative
            snapshot(dest, name)
        actual = files(dest)
        assert actual == expected, [str(p.name) for p in actual.keys() | expected.keys()
                                    if actual.get(p) != expected.get(p)]
        git(dest, "restore", "--source=HEAD~2", "--staged", "--worktree", ".")
        assert files(dest) == before
        print("Verified update and rollback starting with", first)


def package(dest, profile):
    # Only the adapter and driver sources enter the fresh base + extension render.
    consumer = args.ha if profile == "ha" else args.consumer
    drivers = ["light", "switch"] if profile == "ha" else sorted(p.parent.name for p in (consumer / "drivers").glob("*/driver.c4zproj"))
    shutil.copytree(consumer / "src" / profile, dest / "src" / profile)
    if profile == "ha":
        (dest / "documentation").mkdir(exist_ok=True)
        shutil.copyfile(consumer / "documentation/device-setup.md", dest / "documentation/device-setup.md")
    expected = set()
    for name in drivers:
        driver = dest / "drivers" / name
        shutil.copytree(consumer / "drivers" / name, driver)
        project = ElementTree.parse(driver / "driver.c4zproj")
        expected.add(project.getroot().attrib["name"] + ".c4z")
    if profile == "c4":
        subprocess.run(["./test/run_test.sh", "test_driver_restores.lua"], cwd=dest, check=True)
    # Use the shared packaging rule without enabling unrelated consumer build targets.
    include = "include resources/extend/notices.mk"
    assert include in (consumer / "Makefile.local").read_text().splitlines()
    (dest / "Makefile.local").write_text(include + "\n")
    notices = {"LICENSE": "LICENSE", "www/NOTICE.txt": "NOTICE",
               "www/License-xml2lua.txt": "vendor/xml/LICENSE"}
    for path in ("NOTICE", "vendor/xml/LICENSE"):
        assert not (dest / path).exists(), path
        shutil.copyfile(consumer / path, dest / path)
    # Reuse only installed build dependencies, never another consumer's generated code.
    for folder in (".venv", "dist/driverpackager"):
        shutil.copytree(args.ha / folder, dest / folder, symlinks=True)
    # The installed environment already satisfies the pinned base requirements.
    assert (dest / "requirements.txt").read_bytes() == (args.ha / "requirements.txt").read_bytes()
    env = dict(os.environ, PIP_NO_INDEX="1", LUA_PATH="src/?.lua;vendor/?.lua;;")
    subprocess.run(["make", "check-deps", "preprocess", "docs-html", "gen-squishy", "update-xml", "package"],
                   cwd=dest, env=env, check=True)
    packages = dest / "dist/oss/c4z"
    assert {p.name for p in packages.glob("*.c4z")} == expected
    for filename in expected:
        with ZipFile(packages / filename) as archive:
            assert archive.testzip() is None, filename
            assert {"driver.xml", "driver.lua"} <= set(archive.namelist()), filename
            for entry, path in notices.items():
                assert archive.read(entry) == (dest / path).read_bytes(), (filename, entry)
    if profile == "c4":
        with ZipFile(packages / "Extend.ProjectConnector.c4z") as archive:
            lua = archive.read("driver.lua")
            assert b"package.preload['lib.embedded']" in lua
            for child in expected - {"Extend.ProjectConnector.c4z"}:
                assert archive.read("c4z/" + child) == (packages / child).read_bytes()
    print("Verified packages", profile, sorted(expected))


root = Path(__file__).resolve().parents[1]
manifest = json.loads((root / "tests/template-renders/modules.json").read_text())
required = manifest.pop("required")
profiles = json.loads((root / "tests/template-renders/profiles.json").read_text())
with TemporaryDirectory() as tmp:
    tmp = Path(tmp).resolve()
    source = tmp / "source"
    shutil.copytree(root / "template", source / "template")
    shutil.copy(root / "copier.yml", source)
    for flags in product((False, True), repeat=len(manifest)):
        choices = dict(zip(manifest, flags))
        dest = tmp / ("render-" + "-".join(map(str, flags)))
        dest.mkdir()
        base = dest / ".copier-answers.yml"
        base_modules = " ".join(["ui"] + ["light"] * choices["buttons"] + ["blind"] * choices["motion"])
        if args.base:
            embedded = ""
            if args.packages and {k for k, v in choices.items() if v} == set(profiles.get("c4", ())):
                answers = (args.consumer / ".copier-answers.yml").read_text().splitlines()
                embedded = next(s.split(": ", 1)[1] for s in answers if s.startswith("embedded_drivers: "))
            copy_base(dest, PIN, embedded, base_modules)
        else:
            base.write_text("project_name: sample\n")
        original = files(dest)
        subprocess.run(["uvx", "copier", "copy", "--defaults", "--quiet",
                        *options(choices), source, dest], check=True)
        rendered = files(dest)
        assert all(rendered.get(path) == digest for path, digest in original.items())
        answers = dest / ".copier-answers-extend.yml"
        assert answers.exists()
        if args.base:
            assert Path("LICENSE") in original
        modules = required + [module for name in manifest if choices[name] for module in manifest[name]]
        expected = {Path("test/extend/contracts.lua"), Path("test/extend.test.mjs"),
                    Path("resources/extend/notices.mk"), Path("resources/extend/connector-only.mk"),
                    Path("resources/extend/agents.md")}
        expected.update(Path("src/extend") / f"picker.{suffix}" for suffix in ("css", "js", "html"))
        expected.update(Path("src/extend") / f"batch.{suffix}" for suffix in ("js", "html"))
        expected.add(Path("src/extend/ask.js"))
        if choices["motion"]:
            for name in ("fan-connections.xml", "blind-step-connection.xml", "blind_step.lua"):
                expected.add(Path("src/extend") / name)
        for module in modules:
            expected.add(Path("src/extend") / f"{module}.lua")
            expected.add(Path("test/extend") / f"test_{module}.lua")
        for path in expected:
            assert rendered[path] == hashlib.sha256((source / "template" / path).read_bytes()).digest(), path
        expected.add(answers.relative_to(dest))
        assert expected == rendered.keys() - original.keys()
        if args.base:
            runner = ["node", "test/extend.test.mjs"]
            subprocess.run(runner, cwd=dest, check=True)
            if not choices["binary"] and not choices["indicators"]:
                # Reproduce an omitted base library in the disposable render.
                missing = "light" if choices["buttons"] else "blind" if choices["motion"] else "ui"
                library = dest / "src/lib" / missing
                if missing == "blind":
                    library = library.with_suffix(".lua")
                hidden = dest / "omitted"
                library.rename(hidden)
                result = subprocess.run(runner, cwd=dest, capture_output=True, text=True)
                hidden.rename(library)
                assert result.returncode and f"Enable {missing}" in result.stderr, result.stderr
        else:
            # Only these fixtures can run without the base libraries and shim.
            for module in ("source", "endpoint", "exports", "buttons", "indicators", "relay"):
                if module in modules:
                    subprocess.run(["luajit", f"test/extend/test_{module}.lua"], cwd=dest, env=lua, check=True)
        selected = {name for name, enabled in choices.items() if enabled}
        for profile, enabled in list(profiles.items()):
            if selected == set(enabled):
                if args.packages and profile in ("ha", "c4"):
                    package(dest, profile)
                if profile == "ha" and args.ha:
                    env = dict(lua, LUA_PATH=lua["LUA_PATH"].replace(";;", f";{args.ha.resolve()}/src/?.lua;;"))
                    subprocess.run(["luajit", root / "example-driver/ha-paddles.lua"], cwd=dest, env=env, check=True)
                del profiles[profile]
        if args.base and choices["buttons"]:
            subprocess.run(["luajit", root / "example-driver/paddles.lua"], cwd=dest, env=lua, check=True)
        if args.consumer and all(flags):
            consumer = args.consumer.resolve()
            tests = sorted(path for path in (consumer / "test").glob("*/test_*.lua")
                           if path.parent.name != "extend")
            assert tests, f"No adapter tests found under {consumer / 'test'}"
            # Prefer the newly rendered libraries over any older consumer copies.
            env = dict(lua, LUA_PATH=lua["LUA_PATH"].replace(";;", f";{consumer}/src/?.lua;;"))
            for test in tests:
                subprocess.run(["luajit", test], cwd=dest, env=env, check=True)
                print("Verified adapter", test.relative_to(consumer))
        print("Verified render", *modules)
    assert not profiles, f"Untested render profiles: {list(profiles)}"
    if args.upgrades:
        upgrades(source, tmp)
