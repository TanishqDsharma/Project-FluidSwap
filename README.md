# FluidSwap V1

A decentralized exchange for swapping ETH and ERC-20 tokens, built from scratch
in Solidity and modelled on Uniswap V1.

> **Not audited.** This is a learning project. Do not use it with real money.

## How it works

### The constant product formula

Each pool holds ETH and one token. Prices come from the pool's balances, with no
order book:

```
x * y = k        x = ETH reserve, y = token reserve
```

A swap adds to one side and takes from the other so that `k` does not fall.
Larger trades move the price more, and no trade can empty a pool.

### Fees

Every swap pays a 1% fee, taken from the amount sold and left in the pool.
(Uniswap V1 charges 0.3%. A larger fee makes its effect easy to see in tests.)

```
output = (input * 99 * outputReserve) / (inputReserve * 100 + input * 99)
```

Example: in a pool with 10 ETH and 1000 tokens, selling 1 ETH buys about 90.08
tokens.

### Liquidity providers and LP tokens

Anyone can deposit ETH and tokens at the pool's current ratio. They receive LP
tokens, which are shares of the pool:

```
minted    = totalSupply * ethDeposited / ethReserve
withdrawn = reserve * burned / totalSupply        (for ETH and for the token)
```

Fees stay in the pool, so each LP token becomes worth more as people trade. There
is no fixed supply: LP tokens are minted on deposit and burned on withdrawal.

The first deposit sets the price. It also locks 1000 units of LP tokens forever,
so the pool can never be fully emptied.

### Token to token swaps

Every pool is paired with ETH, so swapping token A for token B takes two steps in
one transaction: A for ETH in the first pool, then ETH for B in the second. Each
step pays the 1% fee.

## Contracts

| Contract | Purpose |
|---|---|
| [`Factory`](src/Factory.sol) | Creates one exchange per token and keeps the registry. No owner. |
| [`Exchange`](src/Exchange.sol) | One ETH/token pool. Also the pool's LP token. |
| [`Pricing`](src/libraries/Pricing.sol) | The formula above, in both directions. |

### Exchange functions

| | You choose the amount sold | You choose the amount bought |
|---|---|---|
| ETH to token | `ethToTokenSwapInput` | `ethToTokenSwapOutput` |
| Token to ETH | `tokenToEthSwapInput` | `tokenToEthSwapOutput` |
| Token to token | `tokenToTokenSwapInput` | `tokenToTokenSwapOutput` |

- Each has a `Transfer` version (such as `ethToTokenTransferInput`) that pays
  another address.
- Each takes a price limit and a deadline, and reverts if either is missed.
- The four `get...Price` functions return exactly what the matching ETH swap
  would pay or charge.
- `addLiquidity` and `removeLiquidity` have limits and deadlines too.

The [`IExchange`](src/interfaces/IExchange.sol) interface documents every
parameter, event and error.

## Differences from Uniswap V1

- **Reentrancy lock.** Uniswap V1 pools were drained through ERC-777 callbacks.
  Here every state-changing function is locked, and quotes revert mid-trade.
- **Locked first liquidity.** Makes it unprofitable to inflate the LP token price
  against later depositors.
- **No plain ETH transfers.** Uniswap V1 treated them as a swap with no price
  limit. Here they revert.
- **Transfer-fee tokens are rejected**, because the pool would receive less than
  it accounted for.
- **No `tokenToExchange` functions.** Swaps only go through pools from the same
  factory.

## Known limits

- Quotes are the current pool price, which a single trade can move. **Do not use
  them as a price oracle.**
- If a token turns on a transfer fee after its pool exists, buyers receive less
  than quoted. Liquidity providers can still withdraw.
- If a token can be paused or can block addresses, it can also stop trades and
  withdrawals in its own pool. Other pools are not affected.
- Tokens whose balances change by themselves (rebasing tokens) change the price
  whenever they do.

## Getting started

You need [Foundry](https://book.getfoundry.sh/getting-started/installation).

```bash
git clone --recurse-submodules https://github.com/TanishqDsharma/Project-FluidSwap.git
cd Project-FluidSwap
forge build
forge test
```

Other useful commands:

```bash
FOUNDRY_PROFILE=ci forge test       # more random inputs, as run in CI
forge coverage --ir-minimum         # test coverage
forge fmt                           # format the code
```

### Try it locally

`LocalDemo` creates two test tokens, funds a pool for each and swaps one for the
other. The address is Anvil's first test account.

```bash
anvil
# in a second terminal
forge script script/LocalDemo.s.sol --rpc-url http://127.0.0.1:8545 --broadcast \
  --unlocked --sender 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
```

`script/Deploy.s.sol` deploys only the factory.

## Tests

| Folder | What it checks |
|---|---|
| `test/unit` | Every function, limit, event and error, with exact amounts |
| `test/security` | Reentrancy, forced ETH, share inflation, unusual tokens, and one test for each bug found in the first version |
| `test/fuzz` | Random pools and trades, with 18 and 6 decimal tokens: quotes match swaps and round trips never profit |
| `test/invariant` | Random sequences of calls by several users: LP tokens never lose value to a trade, no funds get stuck, and everyone can withdraw |
| `test/script` | The deploy and demo scripts |

## License

[MIT](LICENSE)
