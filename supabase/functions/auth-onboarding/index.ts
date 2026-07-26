const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/$/, "");
const publishableKey = Deno.env.get("SUPABASE_PUBLISHABLE_KEY")
  ?? Deno.env.get("SUPABASE_ANON_KEY")
  ?? "";

const clientConfig = JSON.stringify({
  projectUrl: supabaseUrl,
  publishableKey,
});

const appJavaScript = `(() => {
  "use strict";

  const config = Object.freeze(${clientConfig});
  const status = document.getElementById("status");
  const form = document.getElementById("password-form");
  const password = document.getElementById("password");
  const confirmation = document.getElementById("password-confirmation");
  const submit = document.getElementById("submit");
  let accessToken = null;

  function setStatus(message, tone) {
    status.textContent = message;
    status.dataset.tone = tone || "info";
  }

  function clearSensitiveState() {
    accessToken = null;
    password.value = "";
    confirmation.value = "";
  }

  const fragment = new URLSearchParams(window.location.hash.slice(1));
  const callbackError = fragment.get("error_description") || fragment.get("error");
  accessToken = fragment.get("access_token");
  const flowType = fragment.get("type");
  window.history.replaceState(
    null,
    document.title,
    window.location.pathname + window.location.search
  );

  if (callbackError) {
    clearSensitiveState();
    setStatus("인증 링크를 처리하지 못했습니다: " + callbackError, "error");
  } else if (accessToken && (flowType === "invite" || flowType === "recovery")) {
    form.hidden = false;
    setStatus("인증 링크를 확인했습니다. 새 비밀번호를 설정하세요.", "success");
  } else {
    clearSensitiveState();
    setStatus("유효한 최신 초대 또는 복구 링크를 이 브라우저에서 여세요.", "error");
  }

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!accessToken) {
      setStatus("유효한 인증 세션이 없습니다. 새 링크를 요청하세요.", "error");
      return;
    }
    if (password.value.length < 14) {
      setStatus("비밀번호는 14자 이상이어야 합니다.", "error");
      return;
    }
    if (password.value !== confirmation.value) {
      setStatus("비밀번호 확인이 일치하지 않습니다.", "error");
      return;
    }

    submit.disabled = true;
    try {
      const updateResponse = await fetch(config.projectUrl + "/auth/v1/user", {
        method: "PUT",
        headers: {
          apikey: config.publishableKey,
          Authorization: "Bearer " + accessToken,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ password: password.value }),
      });
      if (!updateResponse.ok) {
        const body = await updateResponse.json().catch(() => ({}));
        throw new Error(
          body.msg || body.message || "비밀번호 설정 요청이 거절됐습니다."
        );
      }

      const logoutResponse = await fetch(
        config.projectUrl + "/auth/v1/logout?scope=local",
        {
          method: "POST",
          headers: {
            apikey: config.publishableKey,
            Authorization: "Bearer " + accessToken,
          },
        }
      );
      clearSensitiveState();
      form.hidden = true;
      if (!logoutResponse.ok) {
        setStatus(
          "비밀번호는 설정됐지만 세션 종료 확인이 필요합니다. 창을 닫고 Vernier 담당자에게 알려주세요.",
          "error"
        );
        return;
      }
      setStatus(
        "비밀번호를 설정하고 초대 세션을 종료했습니다. 이 창을 닫고 Vernier 담당자에게 완료 사실만 알려주세요.",
        "success"
      );
    } catch (error) {
      setStatus(
        error instanceof Error ? error.message : "알 수 없는 오류가 발생했습니다.",
        "error"
      );
    } finally {
      submit.disabled = false;
    }
  });

  window.addEventListener("pagehide", clearSensitiveState);
})();`;

const html = `<!doctype html>
<html lang="ko">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Scaler 계정 설정</title>
    <style>
      :root { color-scheme: light dark; font-family: system-ui, sans-serif; }
      body { margin: 0; background: #0b1020; color: #e8ecf6; }
      main { width: min(92vw, 560px); margin: 10vh auto; padding: 32px; background: #151b2e; border: 1px solid #303953; border-radius: 18px; }
      h1 { margin-top: 0; font-size: 1.5rem; }
      p { line-height: 1.55; color: #b9c2d8; }
      .status { padding: 14px; border-radius: 10px; background: #202842; color: #dbe5ff; }
      .status[data-tone="success"] { background: #153728; color: #b8f3d0; }
      .status[data-tone="error"] { background: #48202a; color: #ffd3d9; }
      form { display: grid; gap: 12px; margin-top: 22px; }
      label { display: grid; gap: 6px; font-weight: 650; }
      input { padding: 12px; border: 1px solid #44506f; border-radius: 9px; background: #0f1527; color: inherit; }
      button { padding: 12px 16px; border: 0; border-radius: 9px; background: #7aa2ff; color: #081126; font-weight: 750; cursor: pointer; }
      button:disabled { opacity: .55; cursor: wait; }
      [hidden] { display: none !important; }
      .notice { font-size: .9rem; }
    </style>
    <script src="?asset=app" defer></script>
  </head>
  <body>
    <main>
      <h1>Scaler 계정 설정</h1>
      <p id="status" class="status">안전한 초대 링크를 확인하고 있습니다.</p>
      <form id="password-form" hidden>
        <label>
          새 비밀번호
          <input id="password" type="password" autocomplete="new-password" minlength="14" required>
        </label>
        <label>
          새 비밀번호 확인
          <input id="password-confirmation" type="password" autocomplete="new-password" minlength="14" required>
        </label>
        <button id="submit" type="submit">비밀번호 설정 후 세션 종료</button>
      </form>
      <p class="notice">토큰은 서버로 전송하거나 브라우저 저장소에 보관하지 않으며 주소 표시줄에서 즉시 제거합니다.</p>
    </main>
  </body>
</html>`;

function responseHeaders(contentType: string): Headers {
  const projectOrigin = supabaseUrl ? new URL(supabaseUrl).origin : "'none'";
  return new Headers({
    "cache-control": "no-store, max-age=0",
    "content-security-policy":
      "default-src 'none'; "
      + "connect-src " + projectOrigin + "; "
      + "script-src 'self'; style-src 'unsafe-inline'; "
      + "base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    "content-type": contentType,
    "pragma": "no-cache",
    "referrer-policy": "no-referrer",
    "x-content-type-options": "nosniff",
    "x-frame-options": "DENY",
  });
}

Deno.serve((request: Request) => {
  if (!supabaseUrl || !publishableKey) {
    return new Response("Auth callback configuration unavailable\n", {
      status: 503,
      headers: responseHeaders("text/plain; charset=utf-8"),
    });
  }
  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response(null, {
      status: 405,
      headers: { allow: "GET, HEAD" },
    });
  }

  const url = new URL(request.url);
  const isScript = url.searchParams.get("asset") === "app";
  const body = request.method === "HEAD"
    ? null
    : isScript
    ? appJavaScript
    : html;
  return new Response(body, {
    status: 200,
    headers: responseHeaders(
      isScript ? "text/javascript; charset=utf-8" : "text/html; charset=utf-8",
    ),
  });
});
