import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatUGX } from "../api";
import { useAuth } from "../auth";
import { DashboardMetricGrid } from "../components/DashboardMetricGrid";
import DropOffPointsSection from "../components/DropOffPointsSection";

const ACTIVE_STATUSES = new Set([
  "PENDING",
  "ASSIGNED",
  "COLLECTED",
  "IN_TRANSIT",
  "RECEIVED",
]);
const COLLECTED_STATUSES = new Set([
  "COLLECTED",
  "IN_TRANSIT",
  "RECEIVED",
  "PROCESSED",
  "REJECTED",
]);

function sum(values) {
  return values.reduce((total, value) => total + Number(value || 0), 0);
}

async function getAllPages(path) {
  const firstPage = await api(path);
  if (!Array.isArray(firstPage.results)) return firstPage;

  const pageCount =
    firstPage.pages || Math.ceil(firstPage.count / (firstPage.results.length || 20));
  if (pageCount <= 1) return firstPage;

  const [basePath, query = ""] = path.split("?");
  const params = new URLSearchParams(query);
  const remainingPages = await Promise.all(
    Array.from({ length: pageCount - 1 }, (_, index) => {
      params.set("page", String(index + 2));
      return api(`${basePath}?${params.toString()}`);
    }),
  );
  return {
    ...firstPage,
    results: [
      ...firstPage.results,
      ...remainingPages.flatMap((page) => page.results || []),
    ],
  };
}

export default function HomeDashboard() {
  const { user } = useAuth();
  const [result, setResult] = useState({ role: null, dashboard: null, error: "" });

  useEffect(() => {
    let active = true;
    let loading = false;

    async function load() {
      if (loading) return;
      loading = true;
      try {
        const requestPath =
          user.role === "COLLECTOR"
            ? "/requests/list/?scope=mine&page_size=100"
            : "/requests/list/?page_size=100";
        const requestsPromise = getAllPages(requestPath);
        let results;

        if (user.role === "CONSUMER") {
          results = await Promise.all([
            requestsPromise,
            getAllPages("/items/"),
            api("/wallet/"),
          ]);
        } else if (user.role === "COLLECTOR") {
          results = await Promise.all([
            requestsPromise,
            getAllPages("/requests/list/?scope=available&page_size=100"),
          ]);
        } else {
          results = await Promise.all([requestsPromise]);
        }

        if (active) setResult({ role: user.role, dashboard: results, error: "" });
      } catch (loadError) {
        if (active) setResult({ role: user.role, dashboard: null, error: loadError.message });
      } finally {
        loading = false;
      }
    }

    load();
    const refresh = window.setInterval(load, 60000);
    return () => {
      active = false;
      window.clearInterval(refresh);
    };
  }, [user.role]);

  if (result.role !== user.role) return <div>Loading your home…</div>;
  if (result.error) return <div className="alert error">{result.error}</div>;
  if (!result.dashboard) return <div>Loading your home…</div>;

  const dashboard = result.dashboard;
  const requestData = dashboard[0];
  const requests = requestData.results || [];
  const processed = requests.filter((request) => request.status === "PROCESSED");
  let title;
  let description;
  let metrics;
  let actions;
  if (user.role === "CONSUMER") {
    const items = dashboard[1].results || dashboard[1];
    const wallet = dashboard[2].wallet || { balance: 0 };
    title = `Welcome${user.full_name ? `, ${user.full_name}` : ""}`;
    description = "Your recycling activity, rewards, and collection progress.";
    metrics = [
      { label: "Total requests", value: requestData.count },
      {
        label: "Active requests",
        value: requests.filter((request) => ACTIVE_STATUSES.has(request.status)).length,
      },
      { label: "Verified disposals", value: processed.length },
      { label: "E-waste logged", value: sum(items.map((item) => item.quantity)), detail: "items" },
      {
        label: "E-waste collected",
        value: `${sum(requests.filter((request) => COLLECTED_STATUSES.has(request.status)).map((request) => request.measured_weight_kg)).toFixed(2)} kg`,
      },
      {
        label: "Wallet balance",
        value: formatUGX(wallet.ugx_balance ?? wallet.balance),
      },
    ];
    actions = [
      ["/items", "Log e-waste"],
      ["/requests/new", "Request a pickup"],
      ["/wallet", "Open wallet"],
    ];
  } else if (user.role === "COLLECTOR") {
    const available = dashboard[1];
    const inProgress = requests.filter((request) =>
      ["COLLECTED", "IN_TRANSIT"].includes(request.status),
    );
    title = `Collector home${user.full_name ? `, ${user.full_name}` : ""}`;
    description = "Your collection workload and nearby pickup opportunities.";
    metrics = [
      { label: "Assigned requests", value: requestData.count },
      { label: "Ready to collect", value: requests.filter((request) => request.status === "ASSIGNED").length },
      { label: "In progress", value: inProgress.length },
      { label: "Available pickups", value: available.count },
      { label: "Items in assigned requests", value: sum(requests.map((request) => request.item_count)) },
      {
        label: "E-waste collected",
        value: `${sum(requests.filter((request) => COLLECTED_STATUSES.has(request.status)).map((request) => request.measured_weight_kg)).toFixed(2)} kg`,
      },
      { label: "Completed collections", value: requests.filter((request) => ["RECEIVED", "PROCESSED"].includes(request.status)).length },
    ];
    actions = [
      ["/tasks", "View my tasks"],
      ["/available", "Browse pickups"],
    ];
  } else {
    const byStatus = (status) => requests.filter((request) => request.status === status);
    const received = byStatus("RECEIVED");
    const handled = [...received, ...processed];
    title = `Recycler home${user.full_name ? `, ${user.full_name}` : ""}`;
    description = "Incoming shipments, processing workload, and measured collections.";
    metrics = [
      { label: "Incoming shipments", value: byStatus("IN_TRANSIT").length },
      { label: "Awaiting processing", value: received.length },
      { label: "Processed requests", value: processed.length },
      { label: "Units received", value: sum(handled.map((request) => request.processing?.items_received)) },
      { label: "Units processed", value: sum(processed.map((request) => request.processing?.items_received)) },
      {
        label: "E-waste collected",
        value: `${sum(requests.filter((request) => COLLECTED_STATUSES.has(request.status)).map((request) => request.measured_weight_kg)).toFixed(2)} kg`,
      },
    ];
    actions = [
      ["/incoming", "Review incoming shipments"],
      ["/requests", "View tracked requests"],
    ];
  }

  return (
    <div>
      <div className="page-head home-page-head">
        <div>
          <h1>{title}</h1>
          <p>{description}</p>
        </div>
        <div className="actions">
          {actions.map(([to, label]) => (
            <Link className="btn" key={to} to={to}>{label}</Link>
          ))}
          <Link className="btn ghost" to="/activity">View activity</Link>
        </div>
      </div>
      <DashboardMetricGrid metrics={metrics} />
      <DropOffPointsSection
        title="Drop-off points near you"
        description="Browse certified stations and open their positions on the map."
      />
      <section className="card mt">
        <h2>Overview</h2>
        <p className="sub">
          This is your at-a-glance summary. Open Activity for request timelines,
          recent updates, and detailed status breakdowns.
        </p>
        <Link className="btn ghost" to="/requests">Open collection requests</Link>
      </section>
    </div>
  );
}
