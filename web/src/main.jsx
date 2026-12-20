import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import {
  createBrowserRouter,
  isRouteErrorResponse,
  Navigate,
  RouterProvider,
  useLocation,
  useRouteError,
} from "react-router-dom";
import "./styles.css";
import { AuthProvider, useAuth } from "./auth";
import Layout from "./components/Layout";
import Landing from "./pages/Landing";
import MapPage from "./pages/MapPage";
import AuthPage from "./pages/AuthPage";
import ChangePasswordPage from "./pages/ChangePasswordPage";
import ItemsPage from "./pages/consumer/ItemsPage";
import NewRequestPage from "./pages/consumer/NewRequestPage";
import RequestsPage from "./pages/RequestsPage";
import RequestDetailPage from "./pages/RequestDetailPage";
import WalletPage from "./pages/consumer/WalletPage";
import DropOffsPage from "./pages/DropOffsPage";
import NotificationsPage from "./pages/NotificationsPage";
import MessagesPage from "./pages/MessagesPage";
import CollectorTasks from "./pages/collector/CollectorTasks";
import CollectorAvailable from "./pages/collector/CollectorAvailable";
import RecyclerIncoming from "./pages/recycler/RecyclerIncoming";
import AdminDashboard from "./pages/admin/AdminDashboard";
import AdminHomeDashboard from "./pages/admin/AdminHomeDashboard";
import HomeDashboard from "./pages/HomeDashboard";
import ActivityPage from "./pages/ActivityPage";
import UsersPage from "./pages/admin/UsersPage";
import RedemptionsPage from "./pages/admin/RedemptionsPage";
import CategoriesPage from "./pages/admin/CategoriesPage";
import AuditTrailPage from "./pages/admin/AuditTrailPage";
import RewardPolicyPage from "./pages/admin/RewardPolicyPage";

const CHUNK_ERROR =
  /dynamically imported module|Importing a module script failed|Loading chunk/i;

function reloadForNewVersion() {
  try {
    const key = "ecotrace-chunk-reload-at";
    const last = Number(sessionStorage.getItem(key) || 0);
    if (Date.now() - last < 15000) return;
    sessionStorage.setItem(key, String(Date.now()));
  } catch {
    // sessionStorage can be unavailable (private mode); reload regardless.
  }
  window.location.reload();
}

// A new deployment replaces hashed chunks. Old tabs that try to load a removed
// chunk get a friendly full reload instead of a broken screen.
window.addEventListener("vite:preloadError", (event) => {
  event.preventDefault();
  reloadForNewVersion();
});
let swipeStartY = null;
document.addEventListener(
  "touchstart",
  (e) => {
    swipeStartY = e.touches.length ? e.touches[0].clientY : null;
  },
  { passive: true }
);
document.addEventListener(
  "touchmove",
  (e) => {
    if (swipeStartY == null || !e.touches.length) return;
    if (window.scrollY <= 0 && e.touches[0].clientY > swipeStartY + 24) {
      window.location.reload();
    }
  },
  { passive: true }
);
window.addEventListener("unhandledrejection", (event) => {
  const message = event.reason?.message || String(event.reason || "");
  if (CHUNK_ERROR.test(message)) {
    event.preventDefault();
    reloadForNewVersion();
  }
});

function RouteError() {
  const error = useRouteError();
  const message = isRouteErrorResponse(error)
    ? `${error.status} ${error.statusText}`
    : error instanceof Error
      ? error.message
      : "Something went wrong.";
  const staleChunk = CHUNK_ERROR.test(message);
  return (
    <div className="center-page">
      <div className="card" style={{ maxWidth: 520, padding: "2rem" }}>
        <h1>{staleChunk ? "EcoTrace has been updated" : "Something went wrong"}</h1>
        <p className="sub">
          {staleChunk
            ? "Your browser is holding on to an older version of the app. Reload to get the latest one."
            : message}
        </p>
      </div>
    </div>
  );
}

function Home() {
  const { user, loading } = useAuth();
  if (loading) return <div className="center-page">Loading…</div>;
  if (!user) return <Landing />;
  if (user.role === "ADMIN") return <AdminHomeDashboard />;
  return <HomeDashboard />;
}

function Protected({ children, roles, loginPath = "/login" }) {
  const { user, loading } = useAuth();
  const location = useLocation();
  if (loading) return <div className="center-page">Loading…</div>;
  if (!user)
    return <Navigate to={loginPath} replace state={{ from: location }} />;
  if (roles && !roles.includes(user.role)) return <Navigate to="/" replace />;
  return children;
}

const router = createBrowserRouter([
  {
    element: <Layout />,
    errorElement: <RouteError />,
    children: [
      { path: "/", element: <Home /> },
      {
        path: "/activity",
        element: (
          <Protected>
            <ActivityPage />
          </Protected>
        ),
      },
      { path: "/login", element: <AuthPage /> },
      { path: "/register", element: <AuthPage /> },
      { path: "/forgot-password", element: <AuthPage /> },
      {
        path: "/account/password",
        element: (
          <Protected>
            <ChangePasswordPage />
          </Protected>
        ),
      },
      {
        path: "/items",
        element: (
          <Protected roles={["CONSUMER"]}>
            <ItemsPage />
          </Protected>
        ),
      },
      {
        path: "/requests/new",
        element: (
          <Protected roles={["CONSUMER"]}>
            <NewRequestPage />
          </Protected>
        ),
      },
      {
        path: "/requests",
        element: (
          <Protected>
            <RequestsPage />
          </Protected>
        ),
      },
      {
        path: "/requests/:id",
        element: (
          <Protected>
            <RequestDetailPage />
          </Protected>
        ),
      },
      {
        path: "/wallet",
        element: (
          <Protected roles={["CONSUMER"]}>
            <WalletPage />
          </Protected>
        ),
      },
      { path: "/dropoffs", element: <DropOffsPage /> },
      { path: "/map", element: <MapPage /> },
      {
        path: "/notifications",
        element: (
          <Protected>
            <NotificationsPage />
          </Protected>
        ),
      },
      {
        path: "/messages",
        element: (
          <Protected>
            <MessagesPage />
          </Protected>
        ),
      },
      {
        path: "/tasks",
        element: (
          <Protected roles={["COLLECTOR"]}>
            <CollectorTasks />
          </Protected>
        ),
      },
      {
        path: "/available",
        element: (
          <Protected roles={["COLLECTOR"]}>
            <CollectorAvailable />
          </Protected>
        ),
      },
      {
        path: "/incoming",
        element: (
          <Protected roles={["RECYCLER", "ADMIN"]}>
            <RecyclerIncoming />
          </Protected>
        ),
      },
      {
        path: "/admin",
        element: (
          <Protected roles={["ADMIN"]}>
            <AdminDashboard />
          </Protected>
        ),
      },
      {
        path: "/users",
        element: (
          <Protected roles={["ADMIN"]}>
            <UsersPage />
          </Protected>
        ),
      },
      {
        path: "/redemptions",
        element: (
          <Protected roles={["ADMIN"]}>
            <RedemptionsPage />
          </Protected>
        ),
      },
      {
        path: "/reward-settings",
        element: (
          <Protected roles={["ADMIN"]}>
            <RewardPolicyPage />
          </Protected>
        ),
      },
      {
        path: "/categories",
        element: (
          <Protected roles={["ADMIN"]}>
            <CategoriesPage />
          </Protected>
        ),
      },
      {
        path: "/audit",
        element: (
          <Protected roles={["ADMIN"]}>
            <AuditTrailPage />
          </Protected>
        ),
      },
      { path: "*", element: <Navigate to="/" replace /> },
    ],
  },
]);

createRoot(document.getElementById("root")).render(
  <StrictMode>
    <AuthProvider>
      <RouterProvider router={router} />
    </AuthProvider>
  </StrictMode>
);
