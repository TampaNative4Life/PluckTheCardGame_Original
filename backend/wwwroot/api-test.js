"use strict";
const byId = id => document.getElementById(id);
const buttons = ["health", "preview", "import"].map(byId);
let busy = false;
function setBusy(value) {
  busy = value;
  buttons.forEach(button => { button.disabled = value; });
}
async function send(path, options, output) {
  if (busy) return;
  setBusy(true);
  output.textContent = "Working…";
  try {
    const response = await fetch(path, { ...options, cache: "no-store", credentials: "omit" });
    const result = await response.json();
    output.textContent = `HTTP ${response.status}: ${result.status ?? result.message ?? "Request failed"}` +
      (result.matchId ? ` (Match ${result.matchId})` : "");
  } catch {
    output.textContent = "Connection failed. Check that the local Pluck API is running.";
  } finally { setBusy(false); }
}
byId("health").addEventListener("click", () => send("/health", {}, byId("health-result")));
byId("file").addEventListener("change", async () => {
  const file = byId("file").files[0];
  if (!file) return;
  if (file.size > 10 * 1024 * 1024) { byId("result").textContent = "File exceeds 10 MiB."; return; }
  try { byId("journal").value = await file.text(); }
  catch { byId("result").textContent = "Could not read the journal file."; }
});
function submit(apply) {
  if (busy) return;
  const key = byId("key").value.trim();
  if (!/^[0-9a-f]{64}$/i.test(key)) { byId("result").textContent = "Enter the 64-character operator key."; return; }
  const body = byId("journal").value;
  if (!body.trim()) { byId("result").textContent = "Choose or paste a journal."; return; }
  if (apply && !window.confirm("Permanently import this journal into PluckGame?")) return;
  send("/api/v1/matches/" + (apply ? "import" : "preview"), {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Pluck-Operator-Key": key },
    body
  }, byId("result"));
}
byId("preview").addEventListener("click", () => submit(false));
byId("import").addEventListener("click", () => submit(true));
