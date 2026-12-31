// Build index.html (the lab guide) from tools/content.mjs, docs/ and the project's own files.
// Run from the project root:  node tools/build-guide.mjs
import { readFileSync, writeFileSync } from "node:fs";
import { meta, concepts, path, days, tracks, costs, references } from "./content.mjs";
import { size, MODELS, GPUS } from "./sizing.mjs";

const DOCS = [
  ["Skills", ["docs/skills-map.md"]],
  ["Design", ["docs/architecture.md", "docs/security.md", "docs/adr/0001-kserve-standard-mode.md", "docs/adr/0002-istio-gateway-without-sidecars.md", "docs/adr/0003-gpu-sharing.md", "docs/adr/0004-registry-outside-the-cluster.md", "docs/adr/0005-version-policy.md", "docs/adr/0006-secrets.md", "docs/adr/0007-google-cloud-first.md", "docs/adr/0008-terraform-state-and-stacks.md", "docs/adr/0009-keyless-delivery.md", "docs/adr/0010-streaming-and-batch.md", "docs/adr/0011-contracts-and-domains.md", "docs/adr/0012-ai-assistants.md"]],
  ["Lead", ["docs/principal/vision.md", "docs/principal/golden-path.md", "docs/principal/enablement.md", "docs/principal/rfc-template.md", "docs/principal/rfc-example.md"]],
  ["Before the sale", ["docs/sizing.md", "docs/presales/discovery.md", "docs/presales/proposal-worksheet.md"]],
  ["Install", ["docs/install-gcp.md", "docs/install-gke.md", "docs/install-aks.md", "docs/install-rke2-airgap.md"]],
  ["Operate", ["docs/runbooks/data-operations.md", "docs/runbooks/terraform-state.md", "docs/runbooks/daily-operations.md", "docs/runbooks/upgrade.md", "docs/runbooks/rollback.md"]],
  ["Root cause", ["docs/rca/README.md", "docs/rca/01-gpu-pod-pending.md", "docs/rca/02-ttft-breach.md", "docs/rca/03-kv-cache-preemption.md", "docs/rca/04-model-startup-crash.md", "docs/rca/05-image-pull.md", "docs/rca/06-external-secrets.md", "docs/rca/07-argocd-sync.md", "docs/rca/08-gateway-errors.md", "docs/rca/09-gpu-xid.md", "docs/rca/10-metrics-missing.md", "docs/rca/11-stream-backlog.md", "docs/rca/12-cdc-lag.md", "docs/rca/13-bigquery-slow-or-expensive.md", "docs/rca/14-airflow-task.md", "docs/rca/15-dataform-failure.md", "docs/rca/16-access-denied.md", "docs/rca/17-private-connectivity.md", "docs/rca/18-terraform-state.md", "docs/rca/19-contract-broken.md", "docs/rca/template.md", "docs/rca/example-queue-backlog.md"]],
];
const SOURCE_FILES = [
  "README.md", "AGENTS.md", "infra/gcp/modules/data-product/main.tf", "infra/gcp/modules/github-identity/main.tf", "infra/gcp/modules/network/main.tf", "infra/gcp/modules/service-account/main.tf", "infra/gcp/modules/data-lake/main.tf", "infra/gcp/modules/stream-ingest/main.tf", "infra/gcp/modules/cdc-postgres/main.tf", "infra/gcp/modules/gke/main.tf", "infra/gcp/stacks/0-bootstrap/main.tf", "infra/gcp/stacks/1-foundation/main.tf", "infra/gcp/stacks/2-data/main.tf", "infra/gcp/stacks/3-ai/main.tf", "infra/gcp/envs/dev/2-data.tfvars", "infra/gcp/envs/dev/3-ai.tfvars", "infra/gcp/modules/data-product/tests/contract.tftest.hcl", "scripts/tf.sh", "data-products/support-insights.yaml", "data/streaming/ticket_events.py", "data/dataform/definitions/staging/stg_tickets.sqlx", "data/dataform/definitions/products/ticket_facts.sqlx", "data/airflow/dags/support_insights.py", "data/airflow/dags/support/labels.py", "platformctl/contracts.py", "platformctl/plan_gate.py", "platformctl/triage.py", ".github/workflows/ci.yml", ".github/workflows/_terraform.yml", ".github/workflows/infra.yml", ".github/workflows/drift.yml", ".github/workflows/data-release.yml", "gitops/envs/gke.yaml",
  "gitops/platform/components.json", "gitops/platform/templates/applications.yaml", "gitops/envs/kind.yaml", "gitops/envs/aks.yaml", "gitops/envs/rke2.yaml",
  "charts/llm-service/values.yaml", "charts/llm-service/templates/service.yaml", "charts/llm-service/templates/_helpers.tpl",
  "charts/platform-config/templates/runtimes.yaml", "charts/platform-config/templates/gateway.yaml", "charts/platform-config/templates/observability.yaml", "charts/platform-config/rules/llm.yaml",
  "charts/platform-base/templates/namespaces.yaml", "charts/platform-base/templates/secrets.yaml",
  "platform/gpu-operator/values.yaml", "platform/gpu-operator/values-aks.yaml", "platform/gpu-operator/values-gke.yaml", "platform/gpu-operator/values-rke2.yaml", "platform/otel-collector/values.yaml", "platform/kserve/values.yaml",
  "workloads/chat-sim.yaml", "workloads/chat-gpu.yaml", "workloads/chat-small-shared.yaml", "workloads/chat-mig.yaml",
  "labs/gpu-shared.yaml", "labs/gpu-batch.yaml", "labs/gpu-critical.yaml", "labs/gpu-smoke.yaml", "labs/telemetrygen.yaml",
  "infra/kind/cluster.yaml", "infra/aks/main.tf", "infra/aks/variables.tf", "infra/rke2/config.yaml", "infra/rke2/registries.yaml",
  "airgap/build-bundle.sh", "airgap/load-bundle.sh", "airgap/images.txt", "scripts/bootstrap.sh", "scripts/preflight.sh", "scripts/support-bundle.sh",
  "tools/sizing.py", "tools/loadgen.py", "tools/image_list.py",
];

const esc = s => String(s).replace(/[&<>"]/g, ch => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[ch]));
const docIds = new Map(DOCS.flatMap(g => g[1]).map(f => [f, "doc-" + f.replace(/^docs\//, "").replace(/\.md$/, "").replace(/\W+/g, "-")]));

// A small Markdown renderer: only what docs/ uses (headings, tables, lists, code, quotes, links, bold, code spans).
function inline(s, file) {
  const spans = [];
  s = s.replace(/`([^`]+)`/g, (_, x) => { spans.push(x); return "\u0000" + (spans.length - 1) + "\u0000"; });
  s = esc(s).replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
    .replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, text, href) => {
      if (/^https?:/.test(href)) return `<a href="${href}" target="_blank" rel="noopener">${text}</a>`;
      const target = new URL(href, "file:///" + file).pathname.slice(1);
      return docIds.has(target) ? `<a href="#${docIds.get(target)}">${text}</a>` : text;
    });
  return s.replace(/\u0000(\d+)\u0000/g, (_, i) => "<code>" + esc(spans[i]) + "</code>");
}
function markdown(src, file) {
  const L = src.split("\n"), out = [];
  const cells = l => l.trim().replace(/^\||\|$/g, "").split(/(?<!\\)\|(?![^`]*`(?:[^`]*`[^`]*`)*[^`]*$)/).map(x => inline(x.trim().replace(/\\\|/g, "|"), file));
  for (let i = 0; i < L.length;) {
    const l = L[i]; let m;
    if (!l.trim()) { i++; continue; }
    if (l.startsWith("```")) {
      const lang = l.slice(3); const b = []; i++;
      while (!L[i].startsWith("```")) b.push(L[i++]); i++;
      out.push(lang === "mermaid" ? "<p><i>The diagram is in this file in the repository: GitHub draws it for you.</i></p>" : '<div class="code"><button class="copy" type="button">Copy</button><pre>' + esc(b.join("\n")) + "</pre></div>");
    } else if ((m = l.match(/^(#{1,3}) (.*)/))) { out.push(`<h${m[1].length + 1}>${inline(m[2], file)}</h${m[1].length + 1}>`); i++; }
    else if (l.startsWith("|")) {
      const head = cells(l); i += 2; const rows = [];
      while (i < L.length && L[i].startsWith("|")) rows.push(cells(L[i++]));
      const th = head.some(Boolean) ? "<thead><tr>" + head.map(x => `<th>${x}</th>`).join("") + "</tr></thead>" : "";
      out.push(`<table${th ? ' class="stack"' : ""}>${th}<tbody>` + rows.map(r => "<tr>" + r.map(x => `<td>${x}</td>`).join("") + "</tr>").join("") + "</tbody></table>");
    } else if (/^(- |\d+\. )/.test(l)) {
      const tag = l.startsWith("- ") ? "ul" : "ol"; const items = [];
      while (i < L.length && /^(- |\d+\. )/.test(L[i])) items.push(inline(L[i++].replace(/^(- |\d+\. )/, "").replace(/^\[ \] /, "☐ "), file));
      out.push(`<${tag}>` + items.map(x => `<li${x.startsWith("☐") ? ' class="todo"' : ""}>${x}</li>`).join("") + `</${tag}>`);
    } else if (l.startsWith("> ")) { out.push("<blockquote>" + inline(l.slice(2), file) + "</blockquote>"); i++; }
    else { const p = []; while (i < L.length && L[i].trim() && !/^(#{1,3} |```|\||- |\d+\. |> )/.test(L[i])) p.push(L[i++]); out.push("<p>" + inline(p.join(" "), file) + "</p>"); }
  }
  return out.join("\n");
}

const docs = DOCS.map(([group, files]) => ({ group, files: files.map(f => {
  const src = readFileSync(f, "utf8");
  return { id: docIds.get(f), file: f, title: src.match(/^# (.*)/m)[1].replace(/^ADR (\d+): /, "$1 "), html: markdown(src, f) };
}) }));
const source = Object.fromEntries(SOURCE_FILES.map(f => [f, readFileSync(f, "utf8")]));
const data = { meta, concepts, path, days, tracks, costs, references, docs, source };
const json = JSON.stringify(data).replace(/</g, "\\u003c");
const calc = `const MODELS=${JSON.stringify(MODELS)},GPUS=${JSON.stringify(GPUS)};const size=${size.toString()};`;

const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Enterprise AI platform lab</title>
<meta name="claude:search" content="A 30-lab beginner guide to platform engineering on Google Cloud: Terraform modules and state, GitHub Actions without keys, IAM and private networking, BigQuery, Dataflow, Pub/Sub, Datastream, Dataform, Airflow, Knowledge Catalog and data contracts, then KServe and vLLM on GKE and AKS with NVIDIA GPU Operator, MIG, time-slicing and observability. Includes a skills map for a principal platform engineer role, GPU sizing calculator, runbooks, 19 root cause playbooks and source files.">
<style>
:root{color-scheme:light dark;--bg:light-dark(#f4f6f5,#0c1a1e);--card:light-dark(#fff,#12252b);--ink:light-dark(#142d37,#e3efed);--muted:light-dark(#516a72,#9bb4b8);--line:light-dark(#dfe7e5,#24413f);--accent:light-dark(#006b5d,#7ee4c8);--soft:light-dark(#def1e9,#173a36);--warn:light-dark(#fff3dd,#3a2c10);--warnink:light-dark(#77470b,#f3cf8a);--code:#102e36;--head:#102e36}
:root[data-theme=light]{color-scheme:light}:root[data-theme=dark]{color-scheme:dark}
*{box-sizing:border-box;min-width:0}
html{scroll-padding-top:16px}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.6 system-ui,-apple-system,"Segoe UI",sans-serif;overflow-x:clip}
header{background:var(--head);color:#fff;padding:28px max(5vw,16px) 18px}
header .k{font-weight:700;font-size:13px;color:#7ee4c8}
h1{font-size:clamp(32px,5vw,48px);line-height:1.05;margin:8px 0;letter-spacing:-1px}
header p{color:#c6dadb;margin:6px 0 18px;max-width:70ch}
nav{display:flex;flex-wrap:wrap;gap:6px}
button,input{font:inherit;color:inherit}
button{min-height:44px;padding:8px 14px;border:1px solid var(--line);background:var(--card);border-radius:8px;cursor:pointer}
button:hover{border-color:var(--accent)}button:focus-visible,input:focus-visible,a:focus-visible{outline:3px solid #48c9a9;outline-offset:2px}
nav a{color:#fff;text-decoration:none;background:#1b414b;border:1px solid #49646c;border-radius:8px;padding:10px 14px;min-height:44px;display:inline-flex;align-items:center}
nav a.on{background:#a5edd4;color:#12393c;border-color:#a5edd4}
main{display:grid;grid-template-columns:280px minmax(0,1fr);gap:28px;max-width:1240px;margin:24px auto;padding:0 max(16px,2vw)}
aside .cap{font-weight:700;font-size:13px;color:var(--accent)}
aside progress{width:100%;accent-color:#00836f;height:10px}
aside input{width:100%;margin:10px 0;padding:10px 12px;border:1px solid var(--line);border-radius:8px;background:var(--card);font-size:16px}
#list a{display:flex;gap:8px;padding:9px 10px;border-radius:8px;color:inherit;text-decoration:none;font-size:15px}
#list a.on{background:var(--soft);color:var(--accent)}
#list small{color:var(--muted);flex:none;width:3.6em;white-space:nowrap}
#list .track{font-weight:700;font-size:13px;color:var(--muted);padding:12px 10px 2px}
aside p{font-size:13px;color:var(--muted)}
article{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:clamp(18px,3vw,40px)}
h2{font-size:clamp(26px,3.4vw,34px);line-height:1.12;margin:4px 0 12px;letter-spacing:-.5px}
h3{font-size:18px;margin:26px 0 4px}
.meta{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:10px}
.tag{font-size:13px;font-weight:600;padding:3px 10px;border-radius:99px;background:var(--soft);color:var(--accent)}
.tag.cloud{background:var(--warn);color:var(--warnink)}
.route{font-weight:600;color:var(--accent);font-size:14px;border-bottom:1px solid var(--line);padding-bottom:12px;margin-bottom:18px}
.code{position:relative}
pre{background:var(--code);color:#ecfaf7;border-radius:8px;padding:16px;margin:8px 0;overflow-x:auto;font:14px/1.55 ui-monospace,SFMono-Regular,Consolas,monospace}
.copy{position:absolute;top:6px;right:6px;min-height:34px;padding:4px 10px;font-size:13px;background:#1b414b;color:#fff;border-color:#49646c}
.box,.warn{padding:16px;border-radius:8px;margin:18px 0}
.box{background:var(--soft)}.warn{background:var(--warn);color:var(--warnink)}
footer{display:flex;flex-wrap:wrap;gap:8px;margin-top:24px}
footer .done{background:#006b5d;color:#fff;border-color:#006b5d}
a{color:var(--accent)}
.scroll{overflow-x:auto}
table{border-collapse:collapse;width:100%;font-size:15px}
th,td{text-align:left;vertical-align:top;padding:10px 8px;border-bottom:1px solid var(--line)}
th{font-size:14px;color:var(--muted)}
.steps{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px;margin:16px 0}
.steps div{border-left:4px solid var(--accent);padding:6px 10px;background:var(--soft);border-radius:0 8px 8px 0;font-size:14px}
.steps b{display:block}
select{font:inherit;font-size:16px;padding:10px;border-radius:8px;border:1px solid var(--line);background:var(--card);max-width:100%;min-height:44px}
@media(max-width:860px){main{display:block}aside{margin-bottom:18px}#list{max-height:170px;overflow:auto}}
@media(max-width:600px){table{font-size:13px}.stack thead{display:none}.stack tr{display:grid;padding-block:10px;border-bottom:1px solid var(--line)}.stack td{display:flow-root;border:0;padding:3px 0;padding-inline-start:8em;text-align:start}.stack td::before{content:attr(data-l);float:inline-start;width:7.5em;margin-inline-start:-8em;white-space:normal;color:var(--muted)}.stack td:empty{display:none}}
@media print{aside,nav,footer,.copy{display:none}main{display:block}pre{white-space:pre-wrap}}

.calc{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:14px;margin:16px 0}
.calc label{display:block;font-size:14px;font-weight:600}
.calc input,.calc select{width:100%;margin-top:4px;padding:10px;border:1px solid var(--line);border-radius:8px;background:var(--card);font-size:16px;min-height:44px}
.out{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px}
.out div{background:var(--soft);border-radius:8px;padding:12px}.out b{display:block;font-size:26px;line-height:1.2}
.tag.opt{background:none;border:1px solid var(--line);color:var(--muted)}
code{font:.92em ui-monospace,SFMono-Regular,Consolas,monospace;background:var(--soft);padding:1px 5px;border-radius:4px;overflow-wrap:anywhere}
pre code{background:none;padding:0}
dt{font-weight:700;margin-top:14px}dd{margin:2px 0 0}
.docs{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:22px}.docs a{border:1px solid var(--line);border-radius:8px;padding:8px 12px;text-decoration:none;font-size:14px}.docs a.on{background:var(--soft);font-weight:600}
blockquote{margin:14px 0;padding:10px 16px;background:var(--warn);color:var(--warnink);border-radius:8px}
#list a small{width:3.4em}
li.todo{list-style:none;margin-left:-1.3em}
.path td:first-child{white-space:nowrap}
select+h2{margin-top:18px}
</style>
<script>new MutationObserver(()=>{for(const c of document.querySelectorAll('.stack td:not([data-l])')){let i=0,p=c;while(p=p.previousElementSibling)i+=p.colSpan;c.dataset.l=c.closest('table').rows[0].cells[i]?.textContent||''}}).observe(document,{childList:true,subtree:true})</script>
</head>
<body>
<header>
<div class="k">Lab guide · ${days.length} labs, ${days.filter(d => d.kind === "LOCAL").length} of them free</div>
<h1>Enterprise AI platform</h1>
<p>Build a data platform and a model platform on Google Cloud and Kubernetes, step by step, and finish with a reference architecture you can publish.</p>
<nav id="nav"></nav>
</header>
<main>
<aside>
<div class="cap" id="score"></div>
<progress id="bar" max="${days.length}" value="0"></progress>
<input id="query" type="search" placeholder="Search the labs" aria-label="Search the labs">
<div id="list"></div>
<p>Checkmarks stay in this browser only. Keep your evidence folder separately.</p>
</aside>
<article id="view"><h2>Loading the guide…</h2></article>
</main>
<script type="application/json" id="data">${json}</script>
<script>
{
${calc}
const D = JSON.parse(document.getElementById("data").textContent);
const N = D.days.length;
const $ = id => document.getElementById(id);
const esc = s => String(s).replace(/[&<>"']/g, ch => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[ch]));
// Text in the labs names files and flags. Show those as code.
const rich = s => esc(s).replace(/(docs\\/[\\w\\/.-]+\\.md)/g, m => { const f = D.docs.flatMap(g => g.files).find(x => x.file === m); return f ? '<a href="#' + f.id + '">' + esc(f.title) + "</a>" : m; })
  .replace(/(^|[\\s(])((?:workloads|labs|gitops|infra|tools|charts|platform|platformctl|data|data-products|tests|airgap|scripts)\\/[\\w\\/.-]*[\\w])/g, "$1<code>$2</code>")
  .replace(/(^|\\s)(--[a-z][\\w-]*(?:=[\\w.]+)?)/g, "$1<code>$2</code>");
let done = {};
try { done = JSON.parse(localStorage.getItem("enterpriseAiPlatformLab30") || "{}"); } catch (e) {}
const save = () => { try { localStorage.setItem("enterpriseAiPlatformLab30", JSON.stringify(done)); } catch (e) {} };
const DOCS_HOME = "doc-architecture";
const pages = [["start","Start"],["doc-skills-map","Skills map"],["concepts","Concepts"],["lab-1","Labs"],[DOCS_HOME,"Design and runbooks"],["sizing","Sizing calculator"],["costs","Costs"],["references","References"],["source","Source"]];
const allDocs = D.docs.flatMap(g => g.files);
function route() {
  const h = location.hash.slice(1);
  const lab = h.match(/^lab-(\\d+)$/);
  if (lab && +lab[1] >= 1 && +lab[1] <= N) return h;
  return pages.some(p => p[0] === h) || allDocs.some(d => d.id === h) ? h : "start";
}
const code = cmd => '<div class="code"><button class="copy" type="button">Copy</button><pre>' + esc(cmd) + "</pre></div>";
const table = (head, rows) => '<table class="stack"><thead><tr>' + head.map(h => "<th>" + esc(h) + "</th>").join("") + "</tr></thead><tbody>" + rows.map(r => "<tr>" + r.map((v, i) => "<td>" + (i ? esc(v) : "<b>" + esc(v) + "</b>") + "</td>").join("") + "</tr>").join("") + "</tbody></table>";
function side(cur) {
  const q = $("query").value.toLowerCase();
  const count = D.days.filter((_, j) => done[j]).length;
  $("bar").value = count;
  $("score").textContent = count + " of " + N + " complete";
  $("list").innerHTML = D.days.map((d, j) => JSON.stringify(d).toLowerCase().includes(q)
    ? (q ? "" : D.tracks.filter(t => t[0] === j + 1).map(t => '<div class="track">' + esc(t[1]) + "</div>").join("")) + '<a href="#lab-' + (j + 1) + '" class="' + (cur === "lab-" + (j + 1) ? "on" : "") + '"><small>' + (done[j] ? "✓ " : "Lab ") + (j + 1) + "</small>" + esc(d.t) + "</a>" : "").join("") || "<p>No matching labs.</p>";
}
function start() {
  return "<h2>Start here</h2><p>" + esc(D.meta.scenario) + "</p>" +
    '<div class="route">' + esc(D.meta.stack) + "</div>" +
    "<h3>Your path</h3>" + '<div class="path">' + table(["When", "Labs", "What"], D.path) + "</div>" +
    "<h3>How to work through a lab</h3><ol><li>Read the reason first. Say in one sentence what you expect to see.</li><li>Run one block at a time, in Bash, from the project folder.</li><li>Surprised? Good. Find out why before you go on.</li><li>Check the pass line. Save the output in the evidence folder.</li><li>Answer the debrief question in your diary, in your own words.</li></ol>" +
    "<p>You need basic Linux, Git and SQL. From lab 15 you also need basic kubectl: pods, deployments, logs. If one of them is new to you, spend a weekend on it first.</p>" +
    '<div class="warn"><b>What was tested.</b> The Terraform code passes its tests against a fake cloud, the SQL and the streaming pipeline ran on sample data, the Airflow DAG loads, and every Kubernetes manifest matches the official schemas. The labs have not been run end to end on a real cloud account, cluster or GPU yet. If a step behaves differently for you, trust the cluster, and fix the text: that is your first contribution. Labs marked cloud can cost money, so read the Costs page first.</div>' +
    "<h3>You are finished when you can show</h3><ul><li>a pipeline that changes the cloud without a stored key, and a bad change it stopped;</li><li>a data product with a contract, and a quality check that caught a real mistake;</li><li>a model on a GPU, your own measurements, and a sizing based on them;</li><li>two root cause analyses that a customer could read;</li><li>a proposal that got better in a review;</li><li>an empty cloud account.</li></ul>" +
    '<footer><a href="#lab-1"><button type="button" class="done">Start lab 1 →</button></a></footer>';
}
function concepts() {
  return "<h2>The words that explain the rest</h2><p>Read them once now. Come back after lab 14 and again after lab 24: they will read differently.</p><dl>" + D.concepts.map(x => "<dt>" + esc(x[0]) + "</dt><dd>" + esc(x[1]) + "</dd>").join("") + "</dl>";
}
function lab(j) {
  const d = D.days[j];
  return '<div class="meta"><span class="tag">Lab ' + (j + 1) + '</span><span class="tag' + (d.kind === "LOCAL" ? "" : " cloud") + '">' + (d.kind === "LOCAL" ? "your computer" : "cloud") + '</span><span class="tag">' + esc(d.cost) + '</span><span class="tag">' + esc(d.time) + "</span>" + (d.optional ? '<span class="tag opt">optional</span>' : "") + "</div><h2>" + esc(d.t) + "</h2><p>" + rich(d.why) + "</p>" +
    (j === 4 ? '<div class="warn">From here on, labs marked cloud act on a real account and can cost money. Check the project and the current kubectl context before every session.</div>' : "") +
    d.steps.map((s, k) => "<h3>Step " + (k + 1) + "</h3><p>" + rich(s[0]) + "</p>" + code(s[1])).join("") +
    '<div class="box"><b>Pass</b><br>' + rich(d.pass) + "</div><h3>Debrief</h3><p>" + rich(d.debrief) + "</p><footer>" +
    (j ? '<a href="#lab-' + j + '"><button type="button">← Previous</button></a>' : "") +
    '<button type="button" class="done" id="mark" data-j="' + j + '">' + (done[j] ? "✓ Completed" : "Mark complete") + "</button>" +
    (j < N - 1 ? '<a href="#lab-' + (j + 2) + '"><button type="button">Next →</button></a>' : "") + "</footer>";
}
function docView(id) {
  const g = D.docs.find(g => g.files.some(f => f.id === id)), d = g.files.find(f => f.id === id);
  return '<div class="docs" role="navigation" aria-label="Document groups">' + D.docs.map(x => '<a href="#' + x.files[0].id + '" class="' + (x === g ? "on" : "") + '">' + esc(x.group) + "</a>").join("") + "</div>" +
    '<label for="doc">Document</label><br><select id="doc">' + g.files.map(f => '<option value="' + f.id + '"' + (f.id === id ? " selected" : "") + ">" + esc(f.title) + "</option>").join("") + "</select>" + d.html;
}
const F = [["model","Model",Object.keys(MODELS),"qwen2.5-7b"],["gpu","GPU",Object.keys(GPUS),"a100-80"],["rps","Peak requests per second",null,5],["input","Input tokens per request",null,1500],["output","Output tokens per request",null,300],["tps","Measured output tokens/s per replica",null,900],["spares","Spare replicas",null,1],["price","GPU node price, $ per hour",null,4.775]];
function sizingView() {
  return "<h2>Sizing calculator</h2><p>How many GPUs does a workload need? Memory is arithmetic. Throughput is not: 900 is only an example, so measure yours in lab 24.</p>" +
    '<div class="calc">' + F.map(f => "<label>" + f[1] + (f[2] ? '<select id="c-' + f[0] + '">' + f[2].map(o => "<option" + (o === f[3] ? " selected" : "") + ">" + o + "</option>").join("") + "</select>" : '<input id="c-' + f[0] + '" type="number" min="0" step="any" value="' + f[3] + '">') + "</label>").join("") + '</div><div id="calc" aria-live="polite"></div>' +
    '<p>The same calculation as <code>tools/sizing.py</code>: 16-bit weights, 90% GPU memory, one GPU per replica and per node, 30% headroom, at most 256 requests per replica, 1 second to the first token and 0.03 seconds between tokens, 730 hours per month. The method is explained in the <a href="#doc-sizing">sizing guide</a>.</p>';
}
function calcRun() {
  const v = Object.fromEntries(F.map(f => [f[0], f[2] ? $("c-" + f[0]).value : Number($("c-" + f[0]).value)]));
  if (!(v.rps > 0 && v.input > 0 && v.output > 0 && v.tps > 0 && v.spares >= 0 && v.price >= 0)) { $("calc").innerHTML = '<div class="warn">Enter numbers above zero.</div>'; return; }
  const r = size({ ...MODELS[v.model], gpu_gib: GPUS[v.gpu], rps: v.rps, input_tokens: v.input, output_tokens: v.output, tps: v.tps, spares: Math.round(v.spares), node_hour: v.price });
  $("calc").innerHTML = r.fits ? '<div class="out">' + [["GPUs, with spares", r.gpus], ["GPU cost per month", "$" + (r.cost_per_month || 0).toLocaleString("en-US")], ["The limit is", r.limited_by], ["Requests at once, per replica", r.requests_per_replica], ["Weights", r.weights_gib + " GiB"], ["KV cache", r.kv_cache_gib + " GiB"]].map(x => "<div>" + x[0] + "<b>" + x[1] + "</b></div>").join("") + "</div>"
    : '<div class="warn"><b>Does not fit.</b> ' + esc(r.reason) + "</div>";
}
function costsView() {
  return "<h2>Costs</h2><p>" + esc(D.costs.intro) + "</p>" + table(["What", "Price", "Where"], D.costs.rows) + "<h3>Habits</h3><ul>" + D.costs.checklist.map(x => "<li>" + esc(x) + "</li>").join("") + "</ul><p><small>US dollars, late December 2026. Google Cloud: list prices, machine prices for europe-west4 from gcloud-compute.com. Azure: West Europe, Azure Retail Prices API. Spot prices change often: check before you start.</small></p>";
}
function referencesView() {
  let last = "";
  return "<h2>References</h2>" + D.references.map(r => { const h = r[0] !== last ? "<h3>" + esc(r[0]) + "</h3>" : ""; last = r[0]; return h + '<p><a href="' + esc(r[2]) + '" target="_blank" rel="noopener">' + esc(r[1]) + "</a><br>" + esc(r[3]) + "</p>"; }).join("");
}
function sourceView() {
  const files = Object.keys(D.source);
  return "<h2>Source</h2><p>The most important project files, to read next to the labs. The repository has the rest.</p>" +
    '<label for="file">File</label><br><select id="file">' + files.map(f => "<option>" + esc(f) + "</option>").join("") + "</select>" + code(D.source[files[0]]);
}
function render() {
  const r = route(), v = $("view");
  const nav = r.startsWith("lab-") ? "lab-1" : r.startsWith("doc-") && r !== "doc-skills-map" ? DOCS_HOME : r;
  $("nav").innerHTML = pages.map(p => '<a href="#' + p[0] + '" class="' + (p[0] === nav ? "on" : "") + '">' + esc(p[1]) + "</a>").join("");
  side(r);
  if (r.startsWith("lab-")) v.innerHTML = lab(+r.slice(4) - 1);
  else if (r.startsWith("doc-")) { v.innerHTML = docView(r); $("doc").onchange = e => { location.hash = e.target.value; }; }
  else v.innerHTML = { start, concepts, sizing: sizingView, costs: costsView, references: referencesView, source: sourceView }[r]();
  if (r === "sizing") { v.querySelector(".calc").addEventListener("input", calcRun); calcRun(); }
  if (r === "source") $("file").onchange = () => { v.querySelector("pre").textContent = D.source[$("file").value]; };
}
document.addEventListener("click", e => {
  const b = e.target.closest("button");
  if (!b) return;
  if (b.classList.contains("copy")) {
    navigator.clipboard.writeText(b.nextElementSibling.textContent).then(() => { b.textContent = "Copied"; setTimeout(() => b.textContent = "Copy", 1500); }, () => { b.textContent = "Select and copy"; });
  } else if (b.id === "mark") { const j = +b.dataset.j; done[j] = !done[j]; save(); render(); }
});
addEventListener("claude:export", e => e.detail.setRows("#list", D.days.map((d, j) => ({ Lab: String(j + 1), Title: d.t, Where: d.kind, Cost: d.cost, Done: done[j] ? "yes" : "no" }))));
$("query").addEventListener("input", () => side(route()));
addEventListener("hashchange", () => { render(); window.scrollTo(0, 0); });
render();
}
</script>
</body>
</html>
`;
writeFileSync("index.html", html);
console.log("index.html", (html.length / 1024).toFixed(1), "KB,", days.length, "labs,", docIds.size, "documents,", SOURCE_FILES.length, "files");
