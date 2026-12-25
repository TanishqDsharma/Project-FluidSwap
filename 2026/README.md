# NativeExchange

Each market pairs ETH with one standard token. Swaps retain 1% for LPs. Exact output rounds payment up. Reserve ratios must match exactly on subsequent joins. Direct donations are excluded from accounting.

**Unaudited educational build. Use a disposable Anvil chain only.**

## Run locally

Use Bash with Git, Make and Foundry. The CI target is Foundry 1.11.0 and solc 0.8.39. Run these commands from the directory containing this README.

```sh
make deps
make check
make demo
forge test --gas-report
forge coverage
```

Run `anvil` in a second terminal on its default port. Use `make local` to send the demonstration transactions from its first unlocked account. The demo creates a fresh deployment on each run. Never point it at a public endpoint.

## Architecture

```mermaid
flowchart LR
  User --> NativeExchange
  NativeExchange --> Accounting["ETH and token reserves"]
  Accounting --> Result["LP shares"]
```

With one ETH and 100 tokens, swapping 0.1 ETH yields about 9.008 tokens. Output equals y times net input divided by x plus net input.

## Verification

The workflow test executes the scripted scenario and checks resulting balances or state transitions. The fuzz suite runs 1,000 cases. The invariant suite checks the following property after randomized calls.

```solidity
pool.x()<=address(pool).balance && pool.y()<=coin.balanceOf(address(pool))
```

See [the walkthrough](docs/GUIDE.md) for call order and the generated interface reference. [Review trust assumptions](SECURITY.md) before adapting any contract.
