# Local walkthrough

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

## Interface notes

@notice Each market pairs ETH with one standard token. Swaps retain 1% for LPs. Exact output rounds payment up. Reserve ratios must match exactly on subsequent joins. Direct donations are excluded from accounting.
@notice Local demonstration asset. Anyone can mint, so never use it as live collateral.
contract DemoAsset is ERC20 {
@notice Create test balances in base units.

- function faucet(address to, uint256 n) external {
@notice A constant product market. Address zero denotes native ETH, only as asset A.
contract Market is ERC20Permit, ReentrancyGuard {

- function _sync(uint256 u, uint256 v) private {

- function _pull(address asset, uint256 n) private {

- function _take(address asset, uint256 n) private {

- function _pay(address asset, address to, uint256 n) private {
@notice Supply both sides at the reserve ratio. The first provider sets the initial price.

- function join(uint256 u, uint256 v, uint256 minimum) external payable nonReentrant returns (uint256 shares) {
@notice Burn shares for a pro rata withdrawal rounded down in both assets.

- function leave(uint256 shares, uint256 minA, uint256 minB) external nonReentrant {
@notice Quote net output for a gross input in base units.

- function quote(bool forward, uint256 n) public view returns (uint256) {
@notice Set exactOut to request n output and cap input at limit. Otherwise limit is minimum output.

- function trade(bool forward, bool exactOut, uint256 n, uint256 limit, address to, uint256 expiry)
contract NativeExchange {
@notice Create the unique native pool for an ERC-20.

- function create(address token) external returns (Market p) {

## Reproduce measurements

Run forge snapshot to refresh .gas-snapshot. Compare numbers only with the same compiler, optimizer and test inputs. Use forge test -vvvv for per-call event and balance traces.
