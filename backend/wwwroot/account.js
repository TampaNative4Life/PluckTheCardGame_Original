// Task 14 | Account credentials stay in forms; session cookie is HttpOnly.
"use strict";
const byId = id => document.getElementById(id);
const notice = text => { byId("notice").textContent = text; };
const request = async (route, data) => {
    const response = await fetch("/api/v1/auth/" + route, data === undefined ? {cache:"no-store"} : {
        method:"POST", headers:{"Content-Type":"application/json"}, body:JSON.stringify(data), cache:"no-store"
    });
    const result = await response.json();
    if (!response.ok) {
        const error = new Error(result.message || "Account request failed.");
        error.code = result.error;
        throw error;
    }
    return result;
};
function renderPlayer(player) {
    byId("signed-in").hidden = !player;
    byId("sign-in").hidden = !!player;
    byId("register-section").hidden = !!player;
    byId("player").textContent = player ? player.username + " (Player " + player.playerId + ")" : "";
    if (player) byId("change-form").elements.username.value = player.username;
}
function bindForm(id, execute) {
    const form = byId(id);
    form.addEventListener("submit", async event => {
        event.preventDefault();
        const button = form.querySelector("button");
        if (button.disabled) return;
        button.disabled = true;
        try {
            const data = Object.fromEntries(new FormData(form));
            await execute(data);
            form.reset();
        } catch (error) {
            notice(error.message);
            if (error.code === "password_change_required") {
                byId("change-section").open = true;
                byId("change-form").elements.username.value = form.elements.username.value;
            }
        } finally {
            form.querySelectorAll('input[type="password"]').forEach(input => input.value = "");
            button.disabled = false;
        }
    });
}
bindForm("register-form", async data => {
    const player = await request("register", data);
    notice("Account created. Sign in as " + player.username + ".");
    byId("login-user").value = player.username;
    byId("register-section").open = false;
});
bindForm("login-form", async data => {
    const player = await request("login", data);
    renderPlayer(player);
    notice("Signed in.");
});
bindForm("change-form", async data => {
    await request("change-password", data);
    renderPlayer(null);
    byId("login-user").value = data.username;
    notice("Password changed. Sign in with your new password.");
});
byId("logout").addEventListener("click", async () => {
    try { await request("logout", {}); renderPlayer(null); notice("Signed out."); }
    catch (error) { notice(error.message); }
});
request("me").then(renderPlayer).catch(error => {
    renderPlayer(null);
    if (error.code !== "not_authenticated") notice(error.message);
});
