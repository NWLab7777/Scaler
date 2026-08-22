import { createClient } from "@supabase/supabase-js";

const config = Object.freeze({
  projectUrl: "https://hdqqfodlmiratsgohaft.supabase.co",
  publishableKey: "sb_publishable_HLHRSCgIphSL-6dk_91ZEA_InDaXuGy",
  allowedScopes: new Set(["email"]),
});

const supabase = createClient(config.projectUrl, config.publishableKey, {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
    detectSessionInUrl: false,
  },
});

const authorizationId = new URLSearchParams(window.location.search).get(
  "authorization_id",
);
const status = document.getElementById("status");
const loginForm = document.getElementById("login-form");
const email = document.getElementById("email");
const password = document.getElementById("password");
const login = document.getElementById("login");
const consent = document.getElementById("consent");
const clientName = document.getElementById("client-name");
const clientUri = document.getElementById("client-uri");
const redirectUri = document.getElementById("redirect-uri");
const scope = document.getElementById("scope");
const approve = document.getElementById("approve");
const deny = document.getElementById("deny");

function setStatus(message, tone = "info") {
  status.textContent = message;
  status.dataset.tone = tone;
}

function clearCredentials() {
  password.value = "";
}

function redirectToClient(url) {
  clearCredentials();
  window.location.assign(url);
}

function requestedScopes(value) {
  return value.split(" ").map((item) => item.trim()).filter(Boolean);
}

async function showAuthorization() {
  const { data, error } = await supabase.auth.oauth.getAuthorizationDetails(
    authorizationId,
  );
  if (error) throw error;
  if (!data) throw new Error("연결 요청 정보를 불러오지 못했습니다.");
  if ("redirect_url" in data) {
    redirectToClient(data.redirect_url);
    return;
  }

  const scopes = requestedScopes(data.scope);
  if (
    scopes.length === 0 ||
    scopes.some((item) => !config.allowedScopes.has(item))
  ) {
    throw new Error("허용되지 않은 OAuth 범위가 포함된 요청입니다.");
  }

  clientName.textContent = data.client.name || "이름이 없는 클라이언트";
  clientUri.textContent = data.client.uri || "제공되지 않음";
  redirectUri.textContent = data.redirect_uri;
  scope.textContent = scopes.join(", ");
  loginForm.hidden = true;
  consent.hidden = false;
  setStatus("앱과 요청 범위를 확인한 뒤 승인하거나 거절하세요.", "success");
}

async function decide(action) {
  approve.disabled = true;
  deny.disabled = true;
  try {
    const operation = action === "approve"
      ? supabase.auth.oauth.approveAuthorization.bind(supabase.auth.oauth)
      : supabase.auth.oauth.denyAuthorization.bind(supabase.auth.oauth);
    const { data, error } = await operation(authorizationId, {
      skipBrowserRedirect: true,
    });
    if (error) throw error;
    if (!data?.redirect_url) {
      throw new Error("MCP 클라이언트로 돌아갈 주소가 없습니다.");
    }
    redirectToClient(data.redirect_url);
  } catch (error) {
    setStatus(
      error instanceof Error
        ? error.message
        : "연결 결정을 처리하지 못했습니다.",
      "error",
    );
    approve.disabled = false;
    deny.disabled = false;
  }
}

loginForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  login.disabled = true;
  try {
    const { error } = await supabase.auth.signInWithPassword({
      email: email.value,
      password: password.value,
    });
    clearCredentials();
    if (error) throw error;
    await showAuthorization();
  } catch (error) {
    clearCredentials();
    setStatus(
      error instanceof Error ? error.message : "로그인하지 못했습니다.",
      "error",
    );
  } finally {
    login.disabled = false;
  }
});

approve.addEventListener("click", () => decide("approve"));
deny.addEventListener("click", () => decide("deny"));
window.addEventListener("pagehide", clearCredentials);

if (!authorizationId) {
  setStatus("유효한 OAuth 연결 요청이 없습니다.", "error");
} else {
  loginForm.hidden = false;
  setStatus("Vernier 팀 계정으로 로그인해 연결 요청을 확인하세요.");
}
