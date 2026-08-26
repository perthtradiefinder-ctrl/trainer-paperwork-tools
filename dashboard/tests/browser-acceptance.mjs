import { chromium } from "playwright";
import assert from "node:assert/strict";

const base = "http://127.0.0.1:4173/?mock=1";

async function signIn(page){
  await page.goto(base,{waitUntil:"networkidle"});
  await page.getByRole("button",{name:"Sign in as Mak"}).click();
  await page.getByRole("heading",{name:"Work Queue"}).waitFor();
}

const browser = await chromium.launch({headless:true});
try{
  const desktop = await browser.newPage({viewport:{width:1440,height:900}});
  await signIn(desktop);
  assert.equal(await desktop.locator(".queue-table-wrap").evaluate((el)=>getComputedStyle(el).display !== "none"),true);
  assert.equal(await desktop.locator(".queue-cards").evaluate((el)=>getComputedStyle(el).display === "none"),true);
  await desktop.locator("#queue-search").fill("Avery");
  const searchRows=desktop.locator(".queue-table tbody tr");
  assert.ok(await searchRows.count()>=1);
  for(let i=0;i<await searchRows.count();i++)assert.match((await searchRows.nth(i).innerText()).toLowerCase(),/avery/);
  await desktop.getByRole("button",{name:"Clear filters"}).click();
  await desktop.locator('select[data-filter="status"]').selectOption({label:"Blocked"});
  assert.equal(await desktop.locator(".queue-table tbody tr").count(),1);
  await desktop.getByRole("button",{name:"Clear filters"}).click();
  await desktop.locator('button[data-open="w-blocked"]').first().click();
  await desktop.locator(".ready-list").waitFor();
  assert.equal(await desktop.locator(".ready-item").count(),9);
  assert.equal(await desktop.locator(".ready-missing").count(),3);
  assert.equal(await desktop.getByRole("button",{name:"Start assessment"}).isDisabled(),true);
  assert.equal((await desktop.locator("body").innerText()).toLowerCase().includes("override"),false);
  await desktop.getByRole("button",{name:"Close work item"}).click();
  await desktop.locator('button[data-open="w-query"]').first().click();
  await desktop.getByText("Verification Required.",{exact:false}).first().waitFor();
  assert.equal(await desktop.getByRole("button",{name:"Start assessment"}).isDisabled(),true);
  await desktop.getByRole("button",{name:"Close work item"}).click();
  await desktop.locator('button[data-open="w-ready"]').first().click();
  await desktop.locator(".ready-list").waitFor();
  assert.equal(await desktop.getByRole("button",{name:"Start assessment"}).isEnabled(),true);
  await desktop.getByRole("button",{name:"Start assessment"}).click();
  await desktop.locator(".drawer-summary").getByText("In Progress",{exact:true}).waitFor();
  await desktop.screenshot({path:"artifacts/stage46-desktop.png",fullPage:true});

  const mobile = await browser.newPage({viewport:{width:390,height:844},isMobile:true,hasTouch:true});
  await signIn(mobile);
  assert.equal(await mobile.locator(".queue-table-wrap").evaluate((el)=>getComputedStyle(el).display === "none"),true);
  assert.equal(await mobile.locator(".queue-cards").evaluate((el)=>getComputedStyle(el).display !== "none"),true);
  assert.equal(await mobile.evaluate(()=>document.documentElement.scrollWidth <= window.innerWidth),true);
  await mobile.locator('.queue-cards button[data-open="w-blocked"]').first().click();
  await mobile.locator(".ready-list").waitFor();
  assert.equal(await mobile.locator(".ready-item").count(),9);
  assert.equal(await mobile.getByRole("button",{name:"Start assessment"}).isDisabled(),true);
  const layout = await mobile.evaluate(()=>({viewport:window.innerWidth,drawer:document.querySelector('.work-drawer')?.getBoundingClientRect(),items:[...document.querySelectorAll('.ready-item')].map((el)=>el.getBoundingClientRect())}));
  assert.ok(layout.drawer && layout.drawer.width <= layout.viewport + 1);
  for(const rect of layout.items){assert.ok(rect.left >= -1 && rect.right <= layout.viewport + 1);}
  await mobile.screenshot({path:"artifacts/stage46-mobile-390x844.png",fullPage:true});
  console.log("PASS Stage 1-6 browser regression: desktop 1440x900 and mobile 390x844");
}finally{await browser.close();}
