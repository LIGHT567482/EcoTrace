# EcoTrace - Web App

React 19 + Vite single-page app for EcoTrace (see the [root README](../README.md) for the full system).

After sign-in or registration, users land on `/`, a role-specific overview of requests, users, measured e-waste collected in kilograms, and rewards. Detailed request timelines and recent updates are on the separate `/activity` page.

Collectors enter the measured e-waste weight in kilograms when collecting a request. For pickups, EcoTrace sends the consumer a one-time confirmation code together with the measured weight; the collector confirms the handoff with that code. Reward amounts are calculated from the configured points-per-item values and the administrator's UGX-per-point reward policy.

Administrators choose one grouping attribute (such as type, brand, size, model, or material) when adding each category. “Other” allows a custom grouping label.

On small screens, the navigation collapses behind a top-right menu button. Dashboard summary tiles remain in two columns on narrow screens.

Notifications expand to show details and request links. Users can mark them read, delete them individually, or clear all notifications.

```bash
npm install
npm run dev        # http://localhost:5173
npm run build      # production build → dist/
npm run lint       # oxlint
```

Talks to the Django API at `VITE_API_URL` (default `http://localhost:8000/api`). The logo used in the header, footer, sidebar, auth card and landing page is `public/bg.png`; the browser favicon is `public/favicon.png` (circular "e" mark cropped from the same logo).
