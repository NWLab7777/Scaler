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

  function clearCredentials() {
    password.value = "";
    confirmation.value = "";
  }

  function clearSensitiveState() {
    accessToken = null;
    clearCredentials();
  }

  async function responseError(response, fallback) {
    const body = await response.json().catch(() => ({}));
    return body.msg || body.message || fallback;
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
      const newPassword = password.value;
      const userResponse = await fetch(config.projectUrl + "/auth/v1/user", {
        headers: {
          apikey: config.publishableKey,
          Authorization: "Bearer " + accessToken,
        },
      });
      if (!userResponse.ok) {
        throw new Error(
          await responseError(userResponse, "계정 정보를 확인하지 못했습니다."),
        );
      }
      const currentUser = await userResponse.json();
      const accountEmail = currentUser.email;
      if (typeof accountEmail !== "string" || accountEmail.length === 0) {
        throw new Error("복구 계정의 이메일을 확인하지 못했습니다.");
      }

      const updateResponse = await fetch(config.projectUrl + "/auth/v1/user", {
        method: "PUT",
        headers: {
          apikey: config.publishableKey,
          Authorization: "Bearer " + accessToken,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ password: newPassword }),
      });
      if (!updateResponse.ok) {
        throw new Error(
          await responseError(
            updateResponse,
            "비밀번호 설정 요청이 거절됐습니다.",
          ),
        );
      }

      const verificationResponse = await fetch(
        config.projectUrl + "/auth/v1/token?grant_type=password",
        {
          method: "POST",
          headers: {
            apikey: config.publishableKey,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ email: accountEmail, password: newPassword }),
        },
      );
      if (!verificationResponse.ok) {
        throw new Error(
          "비밀번호는 저장됐지만 재로그인 검증에 실패했습니다: " +
            await responseError(
              verificationResponse,
              "새 비밀번호를 확인하지 못했습니다.",
            ),
        );
      }
      const verification = await verificationResponse.json();
      const verifiedAccessToken = verification.access_token;
      if (
        typeof verifiedAccessToken !== "string" ||
        verifiedAccessToken.length === 0
      ) {
        throw new Error("재로그인 응답에 유효한 세션이 없습니다.");
      }

      const logout = (token) =>
        fetch(config.projectUrl + "/auth/v1/logout?scope=local", {
          method: "POST",
          headers: {
            apikey: config.publishableKey,
            Authorization: "Bearer " + token,
          },
        });
      const [verifiedLogoutResponse, recoveryLogoutResponse] =
        await Promise.all([logout(verifiedAccessToken), logout(accessToken)]);
      clearSensitiveState();
      form.hidden = true;
      if (!verifiedLogoutResponse.ok || !recoveryLogoutResponse.ok) {
        setStatus(
          "비밀번호와 재로그인 검증은 성공했지만 세션 종료 확인이 필요합니다. 창을 닫고 Vernier 담당자에게 알려주세요.",
          "error",
        );
        return;
      }
      setStatus(
        "비밀번호 설정과 재로그인 검증을 완료하고 모든 임시 세션을 종료했습니다. 이 창을 닫고 Vernier 담당자에게 완료 사실만 알려주세요.",
        "success",
      );
    } catch (error) {
      clearCredentials();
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
