# Native settlement

First shares equal floor(sqrt(ETH * tokens)). Further deposits must exactly match the existing reserve ratio. The fee-adjusted numerator uses 9,900 of 10,000 input units. LPs receive their share of retained fees on exit.

For an output q, gross input is ceil(x * q * 10000 / ((y - q) * 9900)). A native exact-output swap needs the computed payment as msg.value. If the quote changes before execution, refresh it and retry. There is no native overpayment refund.

## Local walkthrough

Deploy.run initializes the contracts. LocalDemo.run also performs the interactions below. The broadcast sender owns the initial balances and roles. Amounts use base units unless scaled by ether.

~~~solidity

        DemoAsset coin = new DemoAsset();
        NativeExchange factory = new NativeExchange();
        Market pool = factory.create(address(coin));
        coin.faucet(actor, 200 ether);
        coin.approve(address(pool), type(uint256).max);
        pool.join{value: 1 ether}(1 ether, 100 ether, 1);
        pool.trade{value: 0.1 ether}(true, false, 0.1 ether, 8 ether, actor, block.timestamp + 1 hours);

~~~

## Contract reference

### `faucet`

Create test balances in base units.

~~~solidity
function faucet(address to, uint256 n) external
~~~

### `join`

Supply both sides at the reserve ratio. The first provider sets the initial price.

~~~solidity
function join(uint256 u, uint256 v, uint256 minimum) external payable nonReentrant returns (uint256 shares)
~~~

### `leave`

Burn shares for a pro rata withdrawal rounded down in both assets.

~~~solidity
function leave(uint256 shares, uint256 minA, uint256 minB) external nonReentrant
~~~

### `quote`

Quote net output for a gross input in base units.

~~~solidity
function quote(bool forward, uint256 n) public view returns (uint256)
~~~

### `trade`

Set exactOut to request n output and cap input at limit. Otherwise limit is minimum output.

~~~solidity
function trade(bool forward, bool exactOut, uint256 n, uint256 limit, address to, uint256 expiry)
        external
        payable
        nonReentrant
        returns (uint256 spent, uint256 received)
~~~

### `create`

Create the unique native pool for an ERC-20.

~~~solidity
function create(address token) external returns (Market p)
~~~

## Reproduce verification

Use `forge test --match-contract Boundaries -vvvv` for edge cases and `forge test --match-contract Suite` for the complete workflow, fuzz cases and invariants. Run `forge coverage` and inspect the row for `src/NativeExchange.sol`. The combined total also includes dependency code. A passing invariant only checks the property written in the test over the generated calls.

Local verification used Forge 1.3.5 and Solidity 0.8.30 with the Cancun EVM and 200 optimizer runs. The configuration targets Solidity 0.8.39. Regenerate gas measurements with `forge snapshot` when changing the compiler.

## Continuous integration configuration

The following workflow is provided for review. It is inactive until installed at `.github/workflows/portfolio.yml` in the repository root.

~~~yaml
name: Portfolio checks
on: [push, pull_request]
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          submodules: false
      - uses: foundry-rs/foundry-toolchain@v1
        with:
          version: v1.11.0
      - run: |
          if [ -d 2026 ]; then cd 2026; fi
          make deps check demo
          forge test --gas-report
          forge coverage
~~~
