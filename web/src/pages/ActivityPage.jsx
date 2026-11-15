import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatDate } from "../api";
import { useAuth } from "../auth";
import { HomeAnalytics } from "../components/HomeAnalytics";
import { getLastSevenDays, statusCounts } from "../utils/homeAnalytics";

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

export default function ActivityPage() {
  const { user } = useAuth();
  const [data, setData] = useState(null);
  const [error, setError] = useState("");

  useEffect(() => {
    let active = true;
    const requestPath =
      user.role === "COLLECTOR"
        ? "/requests/list/?scope=mine&page_size=100"
        : "/requests/list/?page_size=100";
    const requestsPromise = getAllPages(requestPath);
    const itemsPromise =
      user.role === "CONSUMER" ? getAllPages("/items/?page_size=100") : Promise.resolve([]);

    Promise.all([requestsPromise, itemsPromise])
      .then(([requestData, itemData]) => {
        if (active) {
          setData({
            requests: requestData.results || [],
            items: itemData.results || itemData,
          });
        }
      })
      .catch((loadError) => {
        if (active) setError(loadError.message);
      });

    return () => {
      active = false;
    };
  }, [user.role]);

  if (error) return <div className="alert error">{error}</div>;
  if (!data) return <div>Loading activity…</div>;

  let activityRequests = data.requests;
  let activityData;
  let activityTitle = "Collection requests over the last 7 days";
  if (user.role === "CONSUMER") {
    activityData = getLastSevenDays(data.items, "created_at", (item) => item.quantity);
    activityTitle = "E-waste items logged over the last 7 days";
  } else if (user.role === "RECYCLER") {
    activityRequests = data.requests.filter((request) =>
      ["RECEIVED", "PROCESSED"].includes(request.status),
    );
    activityData = getLastSevenDays(activityRequests, "updated_at");
    activityTitle = "Shipments handled over the last 7 days";
  } else {
    activityData = getLastSevenDays(data.requests);
    if (user.role === "COLLECTOR") activityTitle = "Assigned requests over the last 7 days";
  }

  const recent = [...data.requests]
    .sort((a, b) => new Date(b.updated_at) - new Date(a.updated_at))
    .slice(0, 20);

  return (
    <div>
      <div className="page-head">
        <div>
          <h1>Activity</h1>
          <p>Request timelines, recent updates, and status breakdowns.</p>
        </div>
        <Link className="btn ghost" to="/">Back to overview</Link>
      </div>

      <HomeAnalytics
        statusData={statusCounts(data.requests)}
        activityData={activityData}
        activityTitle={activityTitle}
      />

      <section className="card mt">
        <div className="page-head">
          <div>
            <h2>Recent collection activity</h2>
            <p>Latest collection requests and their measured e-waste weight.</p>
          </div>
          <Link to="/requests">All requests</Link>
        </div>
        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th>Reference</th>
                <th>Status</th>
                <th>Items</th>
                <th>Weight collected</th>
                <th>Updated</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {recent.map((request) => (
                <tr key={request.id}>
                  <td><strong>{request.reference}</strong></td>
                  <td>
                    <span className={`status ${request.status}`}>{request.status_label}</span>
                  </td>
                  <td>{request.item_count}</td>
                  <td>
                    {request.measured_weight_kg == null
                      ? "—"
                      : `${Number(request.measured_weight_kg).toFixed(2)} kg`}
                  </td>
                  <td>{formatDate(request.updated_at)}</td>
                  <td>
                    <Link className="btn ghost small" to={`/requests/${request.id}`}>Open</Link>
                  </td>
                </tr>
              ))}
              {!recent.length && (
                <tr><td colSpan={6} className="empty">No activity yet.</td></tr>
              )}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
