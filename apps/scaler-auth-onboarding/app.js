(() => {
  "use strict";

  const config = Object.freeze({
    projectUrl: "https://hdqqfodlmiratsgohaft.supabase.co",
    publishableKey: "sb_publishable_HLHRSCgIphSL-6dk_91ZEA_InDaXuGy",
  });
  const status = document.getElementById("status");
  const form = document.getElementById("password-form");
  const password = document.getElementById("password");
  const confirmation = document.getElementById("password-confirmation");
  const submit = document.getElementById("submit");
  let accessToken = null;

  function setStatus(message, tone = "info") {
    status.textContent = message;
    status.dataset.tone = tone;
  }

  function clearSensitiveState() {
    accessToken = null;
    password.value = "";
    confirmation.value = "";
  }

  const fragment = new URLSearchParams(window.location.hash.slice(1));
  const callbackError = fragment.get("error_description") ||
    fragment.get("error");
  accessToken = fragment.get("access_token");
  const flowType = fragment.get("type");
  window.history.replaceState(
    null,
    document.title,
    window.location.pathname + window.location.search,
  );

  if (callbackError) {
    clearSensitiveState();
    setStatus("인증 링크를 처리하지 못했습니다: " + callbackError, "error");
  } else if (
    accessToken && (flowType === "invite" || flowType === "recovery")
  ) {
    form.hidden = false;
    setStatus("인증 링크를 확인했습니다. 새 비밀번호를 설정하세요.", "success");
  } else {
    clearSensitiveState();
    setStatus(
      "유효한 최신 초대 또는 복구 링크를 이 브라우저에서 여세요.",
      "error",
    );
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
          body.msg || body.message || "비밀번호 설정 요청이 거절됐습니다.",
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
        },
      );
      clearSensitiveState();
      form.hidden = true;
      if (!logoutResponse.ok) {
        setStatus(
          "비밀번호는 설정됐지만 세션 종료 확인이 필요합니다. 창을 닫고 Vernier 담당자에게 알려주세요.",
          "error",
        );
        return;
      }
      setStatus(
        "비밀번호를 설정하고 초대 세션을 종료했습니다. 이 창을 닫고 Vernier 담당자에게 완료 사실만 알려주세요.",
        "success",
      );
    } catch (error) {
      setStatus(
        error instanceof Error
          ? error.message
          : "알 수 없는 오류가 발생했습니다.",
        "error",
      );
    } finally {
      submit.disabled = false;
    }
  });

  window.addEventListener("pagehide", clearSensitiveState);
})();
