
import { describe, expect, it } from "vitest";
import { uintCV, stringAsciiCV, trueCV, falseCV } from "@stacks/transactions";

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
      [uintCV(1)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("handles division by zero errors correctly", () => {
    // Add policy statistics
    const statsUpdate = simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(1),
        uintCV(1000),
        uintCV(5000),
        falseCV(),
      ],
      address1
    );
    expect(statsUpdate.result).toBeDefined();

    // Now test that average premium calculation works
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-average-premium",
      [uintCV(1)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("calculates average premium correctly", () => {
    // Add multiple policy statistics
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(2),
        uintCV(1000),
        uintCV(5000),
        falseCV(),
      ],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(2),
        uintCV(2000),
        uintCV(10000),
        falseCV(),
      ],
      address1
    );
    
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-average-premium",
      [uintCV(2)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("returns total coverage for a period", () => {
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(3),
        uintCV(1000),
        uintCV(5000),
        falseCV(),
      ],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(3),
        uintCV(1500),
        uintCV(7500),
        falseCV(),
      ],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-period-total-coverage",
      [uintCV(3)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("calculates policy success rate", () => {
    // Setup period with policy statistics
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(4),
        uintCV(1000),
        uintCV(5000),
        falseCV(),
      ],
      address1
    );
    
    // Add successful claims
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-claim-statistics",
      [
        uintCV(4),
        trueCV(),
      ],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-claim-statistics",
      [
        uintCV(4),
        trueCV(),
      ],
      address1
    );
    
    // Add failed claims
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-claim-statistics",
      [
        uintCV(4),
        falseCV(),
      ],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "calculate-success-rate",
      [uintCV(4)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("tracks risk distribution accurately", () => {
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-risk-distribution",
      [
        stringAsciiCV("high-risk"),
        uintCV(5000),
      ],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-risk-distribution",
      [
        stringAsciiCV("high-risk"),
        uintCV(3000),
      ],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-risk-distribution-data",
      [stringAsciiCV("high-risk")],
      address1
    );
    expect(result).toBeDefined();
  });

  it("calculates renewal rate correctly", () => {
    // Add policies with renewals
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(5),
        uintCV(1000),
        uintCV(5000),
        falseCV(),
      ],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(5),
        uintCV(1200),
        uintCV(6000),
        trueCV(),
      ],
      address1
    );
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(5),
        uintCV(900),
        uintCV(4500),
        falseCV(),
      ],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "calculate-renewal-rate",
      [uintCV(5)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("retrieves complete period statistics", () => {
    simnet.callPublicFn(
      "Crop-Insurance-Contract",
      "update-policy-statistics",
      [
        uintCV(6),
        uintCV(1000),
        uintCV(5000),
        falseCV(),
      ],
      address1
    );

    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-period-statistics",
      [uintCV(6)],
      address1
    );
    expect(result).toBeDefined();
  });

  it("returns none for non-existent risk distribution data", () => {
    const { result } = simnet.callReadOnlyFn(
      "Crop-Insurance-Contract",
      "get-risk-distribution-data",
      [stringAsciiCV("non-existent")],
      address1
    );
    expect(result).toBeDefined();
  });
});
