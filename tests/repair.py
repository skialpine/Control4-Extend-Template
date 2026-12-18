"""Exercise both packaged pickers against synthetic adapter responses."""
import argparse
from pathlib import Path
from zipfile import ZipFile

from playwright.sync_api import sync_playwright

parser = argparse.ArgumentParser()
parser.add_argument("connector", type=Path)
parser.add_argument("coordinator", type=Path)
parser.add_argument("--screenshots", type=Path)
args = parser.parse_args()

common = """
window.writes = [];
window.inventory = {revision:"fixture", outlet:"Outlet", ceiling:"Ceiling"};
const missing = [{device:12,old:"old",room:"Study",name:"Desk lamp",
  previous:"Office · Reading lamp",family:"FAMILY"}];
function replace(p) {
  writes.push(p);
  if (writes.length === 1) return {request:p.request,error:"Assignment changed. Cancel and refresh."};
  missing.length = 0;
  return {request:p.request,repaired:true};
}
"""
connector = """
Kit.call = async (cmd,p) => {
  if((cmd==="EXTEND_SETUP" && p.action==="prepare") || (cmd==="EXTEND_PROJECT" && p.action==="add"))
    writes.push({cmd, ...p});
  if(cmd==="EXTEND_SETUP") return {request:p.request,host:42};
  if(cmd==="EXTEND_PROJECT" && p.action==="repair") return replace(p);
  return {request:p.request,revision:inventory.revision,missing,rooms:[{id:1,name:"Study"},{id:2,name:"Hall"}],lights:[
    {id:"a",name:"Pendant",room:"Study",dims:true},
    {id:"b",name:"Reading lamp",room:"Library",dims:true,destination:missing.length?null:"Desk lamp"},
    {id:"c",name:inventory.outlet,room:"Study",dims:false},
    {id:"d",name:inventory.ceiling,room:"Study",dims:true,destination:"Ceiling"}
  ]};
};
Kit.follow=()=>({open:async()=>true,call:Kit.call});
"""
coordinator = """
missing[0].capability = "load";
Kit.connectDriver = opts => {
  Kit.sendCommand = (cmd,p) => {
    if(cmd==="HA_ADD_APPLY") writes.push({cmd, ...p});
    if(cmd==="HA_ADD_GET") opts.handlers.HA_ADD_STATE({request:p.request,can_browse:true,
      rooms:[{id:1,name:"Study"},{id:2,name:"Hall"}],setups:[
        {id:"lighting",name:"Lights and switches"},{id:"light",name:"Lights"},{id:"switch",name:"Switches"}]});
    if(cmd==="HA_REPAIR") opts.handlers.HA_REPAIR_RESULT(replace(p));
    if(cmd==="HA_ADD_BROWSE") {
      const choices = [
        {id:"a",name:"Pendant",area:"Study",capability:"load",family:"light",families:["light"]},
        {id:"b",name:"Reading lamp",area:"Library",capability:"load",existing:!missing.length,family:"light",families:["light"]},
        {id:"c",name:inventory.outlet,area:"Study",capability:"load",family:"switch",families:["switch"]},
        {id:"d",name:inventory.ceiling,area:"Study",capability:"load",family:"light",families:["light"],existing:true},
        {id:"e",name:"Wall",area:"Study",capability:"buttons",family:"light",families:["light"]},
        {id:"f",name:"Offline",area:"Study",capability:"load",family:"light",families:["light"],unavailable:true}
      ].filter(row => p.setup==="lighting" || row.family===p.setup);
      opts.handlers.HA_ADD_PAGE({request:p.request,cursor:1,total:choices.length,
        revision:inventory.revision,missing,choices});
    }
  };
  SwitchUpgradePage.connect=()=>{};
  opts.onConnect();
};
"""


def check(browser, package, adapter, family, width):
    with ZipFile(package) as archive:
        html = archive.read("www/html/index.html").decode()
    pos = html.rindex("Kit.connectDriver({")
    page = browser.new_page(viewport={"width": width, "height": 430})
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.set_default_timeout(3500)
    page.set_content(html[:pos] + common.replace("FAMILY", family) + adapter + html[pos:])

    def snap(name):
        page.evaluate("new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))")
        assert not errors, errors
        assert page.evaluate("document.body.scrollWidth <= innerWidth")
        if args.screenshots:
            page.screenshot(path=args.screenshots / f"{package.stem}-{name}-{width}.png")

    page.check("#pick-a")
    name = page.locator('input[data-field="name"]')
    name.fill("Pending edit")
    page.select_option('select[data-field="room_id"]', "2")
    snap("entry")
    for attempt in range(3):
        page.press("#repair-open", "Enter")
        page.wait_for_selector("#repair-dialog")
        assert page.evaluate("document.activeElement.id") == "repair-title"
        assert page.is_disabled("#repair-confirm")
        assert page.locator("#repair-source option").count() == 2
        page.select_option("#repair-source", "b")
        snap("review")
        if not attempt:
            page.press("#repair-cancel", "Enter")
            assert page.evaluate("document.activeElement.id") == "repair-open"
            assert not page.evaluate("writes")
        else:
            page.press("#repair-confirm", "Enter")
            if attempt == 1:
                page.wait_for_selector("#repair-error")
                assert page.evaluate("document.activeElement.id") == "repair-cancel"
                snap("error")
                page.click("#repair-cancel")
                page.click("#browse")
            else:
                page.wait_for_selector("#repair-result")
                assert page.is_hidden("#repair-open")
                assert page.locator("#pick-b").count() == 0
                assert page.evaluate("document.activeElement.id") == "repair-result"
                snap("saved")
        assert name.input_value() == "Pending edit"
        assert page.input_value('select[data-field="room_id"]') == "2"
    writes = page.evaluate("writes")
    assert len(writes) == 2
    for request in writes:
        assert request["confirmed"] and request["device"] == 12 and request["id"] == "b"
        assert request["old"] == "old" and request["revision"] == "fixture"
        assert request["family"] == family

    # Refresh with an unrelated change, then change just one selected device.
    page.check("#pick-c")
    if family == "light":
        page.select_option("#setup-kind", "light")
        assert page.locator("#pick-c").count() == 0
    page.evaluate('inventory = {...inventory, revision:"next", ceiling:"New ceiling"}')
    page.click("#browse")
    assert page.is_enabled("#review")
    if family == "light":
        snap("filtered")
        page.select_option("#setup-kind", "lighting")
    assert page.is_checked("#pick-a") and page.is_checked("#pick-c")
    page.evaluate('inventory = {...inventory, revision:"last", outlet:"New outlet"}')
    page.click("#browse")
    assert page.is_disabled("#review")
    assert "Outlet" in page.inner_text("#review-blocker")
    snap("changed")
    page.press("#fix-selection", "Enter")
    assert not page.is_checked("#pick-c") and page.is_checked("#pick-a")
    assert name.input_value() == "Pending edit"
    assert page.input_value('select[data-field="room_id"]') == "2"
    assert page.is_enabled("#review") and len(page.evaluate("writes")) == 2
    assert page.evaluate("document.activeElement.id") == "review"
    snap("retained")
    page.close()
    print(package.name, width, "passed")


with sync_playwright() as pl:
    browser = pl.chromium.launch()
    for width in (355, 690):
        check(browser, args.connector, connector, "dimmer", width)
        check(browser, args.coordinator, coordinator, "light", width)
