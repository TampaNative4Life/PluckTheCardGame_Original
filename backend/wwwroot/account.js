// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 71 -> 104. Gameplay engines and CSS unchanged.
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
function signalAuth(){try{localStorage.setItem("pluck.auth.changed",String(Date.now()));}catch(_){}}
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
    await request("register", data);
    notice("If the details are available, check your email for a verification link. No player account is created until you confirm.");
    byId("register-section").open = false;
});
bindForm("login-form", async data => {
    const player = await request("login", data);
    renderPlayer(player);
    signalAuth();notice("Signed in.");
});
bindForm("change-form", async data => {
    await request("change-password", data);
    renderPlayer(null);
    byId("login-user").value = data.username;
    signalAuth();notice("Password changed. Sign in with your new password.");
});
byId("logout").addEventListener("click", async () => {
    try { await request("logout", {}); renderPlayer(null); signalAuth(); notice("Signed out."); }
    catch (error) { notice(error.message); }
});
bindForm("forgot-form",async data=>{
    await request("reset-request",data);
    notice("If your account has a verified email, check your inbox for a password reset link.");
});
byId("verify-email").addEventListener("click",async()=>{
    try{await request("verify-request",{});notice("Check your account email for a verification link.");}catch(error){notice(error.message);}
});
const match=/^#(register|reset|verify)=([A-Fa-f0-9]{64})$/.exec(location.hash);
if(match){
    const purpose=match[1],token=match[2];
    // Do not leave secrets in URL/history. A deliberate submit is required.
    history.replaceState(null,"",location.pathname);
    byId("email-action").hidden=false;
    byId("email-action-title").textContent=purpose==="register"?"Verify email and create account":purpose==="reset"?"Reset your password":"Verify your account email";
    const password=byId("email-action-form").elements.newPassword;
    byId("email-action-password").hidden=purpose==="verify";
    password.required=purpose!=="verify";
    bindForm("email-action-form",async data=>{
        const route=purpose==="register"?"register-confirm":purpose+"-redeem";
        const result=await request(route,{token,...(purpose==="verify"?{}:{newPassword:data.newPassword})});
        byId("email-action").hidden=true;
        if(purpose==="register"){byId("login-user").value=result.username;notice("Account created. Sign in as "+result.username+".");}
        else if(purpose==="reset"){renderPlayer(null);signalAuth();notice("Password reset. Sign in with your new password.");}
        else notice("Email verified.");
    });
}
request("recovery-status").then(result=>{
    if(!result.available){
        byId("register").disabled=true;byId("forgot-form").querySelector("button").disabled=true;byId("verify-email").disabled=true;
        byId("email-status").textContent="Email verification and recovery are unavailable until Pluck email delivery is configured. Existing accounts can still sign in and change passwords.";
    }
}).catch(()=>{byId("register").disabled=true;byId("forgot-form").querySelector("button").disabled=true;byId("verify-email").disabled=true;});
request("me").then(renderPlayer).catch(error => {
    renderPlayer(null);
    if (error.code !== "not_authenticated") notice(error.message);
});
