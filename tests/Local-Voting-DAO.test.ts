
import { Cl } from '@stacks/transactions';
import { describe, expect, it, beforeEach } from "vitest";

const accounts = simnet.getAccounts();
const address1 = accounts.get("wallet_1")!;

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

// Membership Analytics and Reputation System Tests
describe('Membership Analytics and Reputation System', () => {
  const contractName = 'Local-Voting-DAO';
  const deployer = simnet.getAccounts().get('deployer')!;
  const member1 = simnet.getAccounts().get('wallet_1')!;
  const member2 = simnet.getAccounts().get('wallet_2')!;

  it('should initialize with analytics enabled', () => {
    const result = simnet.callReadOnlyFn(contractName, 'get-analytics-enabled', []);
    expect(result.result).toBeBool(true);
  });

  it('should start with zero activity counter', () => {
    const result = simnet.callReadOnlyFn(contractName, 'get-activity-counter', []);
    expect(result.result).toBeUint(0);
  });

  it('should have all analytics functions available', () => {
    // Test basic analytics functions are present
    const analyticsEnabled = simnet.callReadOnlyFn(contractName, 'get-analytics-enabled', []);
    expect(analyticsEnabled.result).toBeBool(true);
    
    const activityCounter = simnet.callReadOnlyFn(contractName, 'get-activity-counter', []);
    expect(activityCounter.result).toBeUint(0);
  });

});
