import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
const css=fs.readFileSync(new URL("../styles.css",import.meta.url),"utf8");
const app=fs.readFileSync(new URL("../app.js",import.meta.url),"utf8");
test("approved brand tokens are exact",()=>{assert.match(css,/--yellow:#FFC20E/);assert.match(css,/--black:#0B0B0B/);assert.match(css,/--graphite:#1E1E1E/);assert.match(css,/--steel:#7A7D81/);assert.match(css,/--white:#FFFFFF/);});
test("tablet and phone responsive contracts exist",()=>{assert.match(css,/@media\(max-width:900px\)/);assert.match(css,/@media\(max-width:620px\)/);assert.match(css,/\.queue-table-wrap\{display:none\}/);assert.match(css,/\.queue-cards\{display:grid/);assert.match(css,/\.work-drawer\{width:100vw/);assert.match(css,/\.queue-card \.btn\{min-height:50px\}/);assert.match(css,/\.drawer-actions \.btn\{width:100%;min-height:50px\}/);});
test("required navigation and queue filters are present",()=>{for(const label of ["Dashboard","People","Work Queue","Matrix","Close-Out & Handover","Reports","Integrations","Audit","Settings"])assert.ok(app.includes(label),label);for(const label of ["Status","Priority","Pathway","Department","Role","Availability","Due date","Source","Owner"])assert.ok(app.includes(`filterSelect(\"${label}\"`),label);assert.ok(app.includes("Search candidate or requirement"));});
test("public demo has no generic override control",()=>{assert.equal(/override/i.test(app),false);});
