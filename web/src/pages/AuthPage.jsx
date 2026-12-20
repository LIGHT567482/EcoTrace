import { useEffect, useState } from "react";
import { Navigate, useLocation, useNavigate } from "react-router-dom";
import { confirmPasswordReset, login, register, requestPasswordReset } from "../api";
import { useAuth } from "../auth";
import Landing from "./Landing";

function formatErrors(err) {
  if (err.data && typeof err.data === "object" && !err.data.detail) {
    const msgs = Object.entries(err.data)
      .map(([k, v]) => `${k}: ${Array.isArray(v) ? v.join(", ") : v}`)
      .join(" · ");
    return msgs || err.message;
  }
  return err.message;
}

export default function AuthPage() {
  const location = useLocation();
  const isRegister = location.pathname === "/register";
  const isForgot = location.pathname === "/forgot-password";
  const from = location.state?.from;
  const navigate = useNavigate();
  const { setUser, user, loading } = useAuth();
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [showPw, setShowPw] = useState(false);
  const [resetStep, setResetStep] = useState("phone");
  const [resetNote, setResetNote] = useState("");
  const [reset, setReset] = useState({
    phone: location.state?.phone || "",
    code: "",
    password: "",
  });
  const [form, setForm] = useState({
    phone: "",
    password: "",
    full_name: "",
    town: "Kansanga",
    address: "",
  });

  const close = () => navigate("/", { replace: true });

  useEffect(() => {
    const onKey = (e) => {
      if (e.key === "Escape") close();
    };
    document.body.classList.add("auth-open");
    window.addEventListener("keydown", onKey);
    return () => {
      document.body.classList.remove("auth-open");
      window.removeEventListener("keydown", onKey);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  if (loading) return <div className="center-page">Loading…</div>;
  if (user) return <Navigate to="/" replace />;

  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  const setResetField = (k) => (e) =>
    setReset({ ...reset, [k]: e.target.value });

  async function submit(e) {
    e.preventDefault();
    setError("");
    setBusy(true);
    try {
      const nextUser = isRegister
        ? await register(form)
        : await login(form.phone, form.password);
      setUser(nextUser);
      navigate(
        from ? { pathname: from.pathname, search: from.search } : "/",
        { replace: true }
      );
    } catch (err) {
      setError(formatErrors(err));
    } finally {
      setBusy(false);
    }
  }

  async function submitReset(e) {
    e.preventDefault();
    setError("");
    setBusy(true);
    try {
      if (resetStep === "phone") {
        const data = await requestPasswordReset(reset.phone);
        setResetNote(data.detail);
        setResetStep("code");
      } else {
        const data = await confirmPasswordReset({
          phone: reset.phone,
          code: reset.code,
          new_password: reset.password,
        });
        setUser(data.user);
        navigate("/", { replace: true });
      }
    } catch (err) {
      setError(formatErrors(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <Landing />
      <div
        className="auth-overlay"
        role="presentation"
        onMouseDown={(e) => {
          if (e.target === e.currentTarget) close();
        }}
      >
        <div
          className="auth-card auth-modal"
          role="dialog"
          aria-modal="true"
          aria-label={isRegister ? "Create your account" : "Sign in"}
        >
          <button
            type="button"
            className="auth-close"
            onClick={close}
            aria-label="Close"
            title="Close"
          >
            ×
          </button>
          <img className="auth-logo" src="/bg.png" alt="EcoTrace logo" />

          {isForgot ? (
            <>
              <p className="muted">
                {resetStep === "phone"
                  ? "Enter your phone number to reset your password"
                  : "Enter the 6-digit code from your administrator, then pick a new password"}
              </p>
              {error && <div className="alert error">{error}</div>}
              {resetNote && resetStep === "code" && (
                <div className="alert">{resetNote}</div>
              )}
              <form className="form" onSubmit={submitReset}>
                {resetStep === "phone" ? (
                  <label className="field">
                    Phone number
                    <input
                      value={reset.phone}
                      onChange={setResetField("phone")}
                      placeholder="+2567…"
                      required
                    />
                  </label>
                ) : (
                  <>
                    <label className="field">
                      Reset code
                      <input
                        value={reset.code}
                        onChange={setResetField("code")}
                        placeholder="6-digit code"
                        inputMode="numeric"
                        pattern="\d{6}"
                        maxLength={6}
                        required
                      />
                    </label>
                    <label className="field">
                      New password
                      <input
                        type={showPw ? "text" : "password"}
                        value={reset.password}
                        onChange={setResetField("password")}
                        minLength={8}
                        required
                      />
                    </label>
                  </>
                )}
                <button className="btn" disabled={busy}>
                  {busy
                    ? "Please wait…"
                    : resetStep === "phone"
                    ? "Send reset request"
                    : "Set new password"}
                </button>
              </form>
              <p className="muted" style={{ marginTop: 12 }}>
                {resetStep === "code" ? (
                  <button
                    type="button"
                    className="link-btn"
                    onClick={() => {
                      setResetStep("phone");
                      setResetNote("");
                      setError("");
                    }}
                  >
                    Use a different number
                  </button>
                ) : null}{" "}
                <button
                  type="button"
                  className="link-btn"
                  onClick={() => navigate("/login", { state: location.state })}
                >
                  Back to sign in
                </button>
              </p>
            </>
          ) : (
            <>
              <p className="muted">
                {isRegister ? "Create your account" : "Sign in to continue"}
              </p>
              {error && <div className="alert error">{error}</div>}
              <div className="tabs">
                <button
                  type="button"
                  className={!isRegister ? "active" : ""}
                  onClick={() => navigate("/login", { state: location.state })}
                >
                  Sign in
                </button>
                <button
                  type="button"
                  className={isRegister ? "active" : ""}
                  onClick={() => navigate("/register", { state: location.state })}
                >
                  Register
                </button>
              </div>
              <form className="form" onSubmit={submit}>
                <label className="field">
                  Phone number
                  <input
                    value={form.phone}
                    onChange={set("phone")}
                    placeholder="+2567…"
                    required
                  />
                </label>
                <label className="field">
                  Password
                  <span className="pw-wrap">
                    <input
                      type={showPw ? "text" : "password"}
                      value={form.password}
                      onChange={set("password")}
                      required
                    />
                    <button
                      type="button"
                      className="pw-toggle"
                      onClick={() => setShowPw((v) => !v)}
                      aria-label={showPw ? "Hide password" : "Show password"}
                      title={showPw ? "Hide password" : "Show password"}
                    >
                      <svg
                        width="18"
                        height="18"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        strokeWidth="2"
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        aria-hidden="true"
                      >
                        {showPw ? (
                          <>
                            <path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19m-6.72-1.07a3 3 0 1 1-4.24-4.24" />
                            <line x1="1" y1="1" x2="23" y2="23" />
                          </>
                        ) : (
                          <>
                            <path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z" />
                            <circle cx="12" cy="12" r="3" />
                          </>
                        )}
                      </svg>
                    </button>
                  </span>
                </label>
                {isRegister && (
                  <>
                    <label className="field">
                      Full name
                      <input
                        value={form.full_name}
                        onChange={set("full_name")}
                        required
                      />
                    </label>
                    <label className="field">
                      Town / area
                      <input value={form.town} onChange={set("town")} required />
                    </label>
                    <label className="field">
                      Address (optional; required before pickup if no map location)
                      <input value={form.address} onChange={set("address")} />
                    </label>
                  </>
                )}
                <button className="btn" disabled={busy}>
                  {busy ? "Please wait…" : isRegister ? "Create account" : "Sign in"}
                </button>
                {!isRegister && (
                  <p style={{ margin: "4px 0 0", textAlign: "center" }}>
                    <button
                      type="button"
                      className="link-btn"
                      onClick={() =>
                        navigate("/forgot-password", {
                          state: { ...location.state, phone: form.phone },
                        })
                      }
                    >
                      Forgot password?
                    </button>
                  </p>
                )}
              </form>
            </>
          )}
        </div>
      </div>
    </>
  );
}
