import { useEffect, useState } from "react";

const THEME_KEY = "ecotrace-theme";

function savedDark() {
  if (typeof localStorage === "undefined") return false;
  return localStorage.getItem(THEME_KEY) === "dark";
}

export default function ThemeToggle() {
  const [dark, setDark] = useState(savedDark);

  useEffect(() => {
    document.documentElement.classList.toggle("dark", dark);
    try {
      localStorage.setItem(THEME_KEY, dark ? "dark" : "light");
    } catch {
      // localStorage can be unavailable.
    }
  }, [dark]);

  return (
    <button
      type="button"
      className="btn ghost"
      onClick={() => setDark((d) => !d)}
    >
      {dark ? "Light mode" : "Dark mode"}
    </button>
  );
}
