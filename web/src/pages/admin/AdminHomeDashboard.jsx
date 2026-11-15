import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatUGX } from "../../api";
import { useAuth } from "../../auth";
import { DashboardMetricGrid } from "../../components/DashboardMetricGrid";
import DropOffPointsSection from "../../components/DropOffPointsSection";

export default function AdminHomeDashboard() {
  const { user } = useAuth();
  const [data, setData] = useState(null);
  const [error, setError] = useState("");

  useEffect(() => {
    let active = true;
    let loading = false;

    async function load() {
      if (loading) return;
      loading = true;
      try {
        const [summary, wallet] = await Promise.all([
          api("/reports/summary/"),
          api("/wallet/stats/"),
        ]);
        if (active) {
          setData({
            summary,
            wallet,
          });
        }
      } catch (loadError) {
        if (active) setError(loadError.message);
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
  }, []);

  if (error) return <div className="alert error">{error}</div>;
  if (!data) return <div>Loading administrator home…</div>;

  const lastName = user?.full_name?.trim().split(/\s+/).at(-1) || "Administrator";
  const totalUsers = Object.values(data.summary.users_by_role || {}).reduce(
    (total, count) => total + Number(count || 0),
    0,
  );
  const metrics = [
    {
      label: "Total requests",
      value: data.summary.total_requests || 0,
    },
    { label: "Registered users", value: totalUsers },
    { label: "Processed requests", value: data.summary.processed_requests || 0 },
    { label: "Items collected", value: data.summary.recycled_items || 0 },
    {
      label: "E-waste collected",
      value: `${Number(data.summary.collected_weight_kg || 0).toFixed(2)} kg`,
    },
    {
      label: "Reward credits",
      value: formatUGX(data.summary.reward_credits_ugx),
      link: { to: "/redemptions", label: "Manage redemptions" },
    },
    {
      label: "Pending payouts",
      value: data.wallet.pending_redemptions || 0,
      link: { to: "/redemptions", label: "Review payouts" },
    },
  ];

  return (
    <div>
      <div className="page-head">
        <div>
          <h1>Welcome, {lastName}</h1>
          <p>System-wide snapshot of users, collections, measured e-waste, and rewards.</p>
        </div>
        <div className="actions">
          <Link className="btn" to="/admin">
            Open full reports
          </Link>
          <Link className="btn ghost" to="/requests">
            Review requests
          </Link>
          <Link className="btn ghost" to="/dropoffs">
            Manage drop-off points
          </Link>
          <Link className="btn ghost" to="/activity">View activity</Link>
        </div>
      </div>

      <DashboardMetricGrid metrics={metrics} />
      <DropOffPointsSection
        title="Active drop-off stations"
        description="Review station locations and open each position on the map."
      />

      <section className="card mt">
        <h2>Operational overview</h2>
        <p className="sub">
          The home page summarizes totals across the system. Activity contains the
          detailed timelines and request status breakdown.
        </p>
      </section>
    </div>
  );
}
