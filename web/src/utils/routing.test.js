import { afterEach, describe, expect, it, vi } from "vitest";
import { getDirectRouteGuide, getShortestRoadRoute } from "./routing";

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("getShortestRoadRoute", () => {
  it("chooses the shortest returned road alternative and converts its geometry", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(
        new Response(
          JSON.stringify({
            code: "Ok",
            routes: [
              {
                distance: 1400,
                duration: 300,
                geometry: { coordinates: [[32.58, 0.32], [32.59, 0.33]] },
                legs: [{ steps: [] }],
              },
              {
                distance: 900,
                duration: 240,
                geometry: { coordinates: [[32.58, 0.32], [32.585, 0.325]] },
                legs: [
                  {
                    steps: [
                      {
                        distance: 400,
                        name: "Kansanga Road",
                        maneuver: { type: "turn", modifier: "left" },
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          { status: 200, headers: { "Content-Type": "application/json" } },
        ),
      ),
    );

    const route = await getShortestRoadRoute(
      { lat: 0.32, lng: 32.58 },
      { lat: 0.325, lng: 32.585 },
    );

    expect(route.distance).toBe(900);
    expect(route.coordinates).toEqual([
      [0.32, 32.58],
      [0.325, 32.585],
    ]);
    expect(route.steps).toEqual(["Turn left onto Kansanga Road · 400 m"]);
    expect(fetch).toHaveBeenCalledWith(
      expect.stringContaining("alternatives=3"),
      expect.objectContaining({ signal: expect.any(AbortSignal) }),
    );
  });

  it("keeps direct guidance inside the app when road routing fails", () => {
    const route = getDirectRouteGuide(
      { lat: 0.2872, lng: 32.6078 },
      { lat: 0.2972, lng: 32.6078 },
    );

    expect(route.direct).toBe(true);
    expect(route.distance).toBeGreaterThan(1000);
    expect(route.coordinates).toEqual([
      [0.2872, 32.6078],
      [0.2972, 32.6078],
    ]);
    expect(route.steps.length).toBeGreaterThan(0);
  });

  it("reports when the routing service cannot find a route", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(
        new Response(JSON.stringify({ code: "NoRoute", routes: [] }), {
          status: 200,
          headers: { "Content-Type": "application/json" },
        }),
      ),
    );

    await expect(
      getShortestRoadRoute(
        { lat: 0.32, lng: 32.58 },
        { lat: 0.325, lng: 32.585 },
      ),
    ).rejects.toThrow("No road route found");
  });
});
