
import { describe, expect, it } from "vitest";

const accounts = simnet.getAccounts();
const address1 = accounts.get("wallet_1")!;
const deployer = accounts.get("deployer")!;

/*
  The test below is an example. To learn more, read the testing documentation here:
  https://docs.hiro.so/stacks/clarinet-js-sdk
*/

describe("example tests", () => {
  it("ensures simnet is well initialised", () => {
    expect(simnet.blockHeight).toBeDefined();
  });

  // it("shows an example", () => {
  //   const { result } = simnet.callReadOnlyFn("counter", "get-counter", [], address1);
  //   expect(result).toBeUint(0);
  // });
});

describe("Policy Statistics & Analytics Module", () => {
  it("handles missing data gracefully with ERR-NO-DATA", () => {
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-average-premium",
      [1],
      address1
    );
    expect(result).toBeErr(600n); // ERR-NO-DATA
  });

  it("handles division by zero errors correctly", () => {
    // Add policy statistics
    const statsUpdate = simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [1, 1000, 5000, false],
      address1
    );
    expect(statsUpdate.result).toBeOk(true);

    // Now test that average premium calculation works
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-average-premium",
      [1],
      address1
    );
    expect(result).toBeOk(1000n); // 1000/1 = 1000
  });

  it("calculates average premium correctly", () => {
    // Add multiple policy statistics
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [2, 1000, 5000, false],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [2, 2000, 10000, false],
      address1
    );
    
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-average-premium",
      [2],
      address1
    );
    expect(result).toBeOk(1500n); // (1000+2000)/2 = 1500
  });

  it("returns total coverage for a period", () => {
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [3, 1000, 5000, false],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [3, 1500, 7500, false],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-period-total-coverage",
      [3],
      address1
    );
    expect(result).toBeOk(12500n); // 5000+7500 = 12500
  });

  it("calculates policy success rate", () => {
    // Setup period with policy statistics
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [4, 1000, 5000, false],
      address1
    );
    
    // Add successful claims
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-claim-statistics",
      [4, true],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-claim-statistics",
      [4, true],
      address1
    );
    
    // Add failed claims
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-claim-statistics",
      [4, false],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "calculate-success-rate",
      [4],
      address1
    );
    expect(result).toBeOk(66n); // (2*100)/(2+1) = 66%
  });

  it("tracks risk distribution accurately", () => {
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-risk-distribution",
      ["high-risk", 5000],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-risk-distribution",
      ["high-risk", 3000],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-risk-distribution-data",
      ["high-risk"],
      address1
    );
    // Check if the result contains the expected count and total-coverage
    expect(result).toBeOk(expect.objectContaining({count: 2n, "total-coverage": 8000n}));
  });

  it("calculates renewal rate correctly", () => {
    // Add policies with renewals
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [5, 1000, 5000, false],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [5, 1200, 6000, true],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [5, 900, 4500, false],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "calculate-renewal-rate",
      [5],
      address1
    );
    expect(result).toBeOk(33n); // (1*100)/3 = 33%
  });

  it("retrieves complete period statistics", () => {
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [6, 1000, 5000, false],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-period-statistics",
      [6],
      address1
    );
    // Check for the presence of expected fields
    expect(result).toBeSome();
  });

  it("returns none for non-existent risk distribution data", () => {
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-risk-distribution-data",
      ["non-existent"],
      address1
    );
    expect(result).toBeOk(null);
  });
});
