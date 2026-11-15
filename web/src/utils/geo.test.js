import { describe, expect, it } from "vitest";
import { isWithinKansanga, KANSANGA } from "./geo";

describe("Kansanga station boundary", () => {
  it("allows locations within the configured area", () => {
    expect(isWithinKansanga(KANSANGA)).toBe(true);
    expect(isWithinKansanga({ lat: 0.2972, lng: 32.6078 })).toBe(true);
    expect(isWithinKansanga({ lat: 0.2872, lng: 32.5978 })).toBe(true);
  });

  it("rejects locations outside the configured area", () => {
    expect(isWithinKansanga({ lat: 0.3172, lng: 32.6078 })).toBe(false);
    expect(isWithinKansanga({ lat: 0.3236, lng: 32.5866 })).toBe(false);
  });
});
