// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Address.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";
/// @notice Each market pairs ETH with one standard token. Swaps retain 1% for LPs. Exact output rounds payment up. Reserve ratios must match exactly on subsequent joins. Direct donations are excluded from accounting.
/// @notice Local demonstration asset. Anyone can mint, so never use it as live collateral.

contract DemoAsset is ERC20 {
    constructor() ERC20("Demo", "DEMO") {}
    /// @notice Create test balances in base units.

    function faucet(address to, uint256 n) external {
        _mint(to, n);
    }
}
/// @notice A constant product market. Address zero denotes native ETH, only as asset A.

contract Market is ERC20Permit, ReentrancyGuard {
    using SafeERC20 for IERC20;

    address public immutable a;
    address public immutable b;
    address public immutable treasury;
    uint256 public x;
    uint256 public y;
    uint256 public cumulative;
    uint256 public last;
    uint256 public constant FEE = 100;

    event Sync(uint256 reserveA, uint256 reserveB);

    constructor(address first, address second, address fees) ERC20("Market Share", "LP") ERC20Permit("Market Share") {
        require(first != second && second != address(0) && fees != address(0));
        a = first;
        b = second;
        treasury = fees;
        last = block.timestamp;
    }
    // Integrate the previous spot price before installing a new reserve pair.

    function _sync(uint256 u, uint256 v) private {
        require(u <= type(uint112).max && v <= type(uint112).max);
        if (x != 0) cumulative += y * 1e18 / x * (block.timestamp - last);
        last = block.timestamp;
        x = u;
        y = v;
        emit Sync(u, v);
    }

    function _pull(address asset, uint256 n) private {
        require(msg.value == (asset == address(0) ? n : 0));
        if (asset != address(0)) _take(asset, n);
    }

    function _take(address asset, uint256 n) private {
        IERC20 t = IERC20(asset);
        uint256 old = t.balanceOf(address(this));
        t.safeTransferFrom(msg.sender, address(this), n);
        require(t.balanceOf(address(this)) == old + n);
    }

    function _pay(address asset, address to, uint256 n) private {
        if (asset == address(0)) Address.sendValue(payable(to), n);
        else IERC20(asset).safeTransfer(to, n);
    }
    /// @notice Supply both sides at the reserve ratio. The first provider sets the initial price.

    function join(uint256 u, uint256 v, uint256 minimum) external payable nonReentrant returns (uint256 shares) {
        require(u > 0 && v > 0 && u <= type(uint112).max && v <= type(uint112).max);
        if (x == 0) {
            shares = Math.sqrt(u * v);
        } else {
            require(u * y == v * x);
            shares = u * totalSupply() / x;
        }
        require(shares >= minimum && shares > 0);
        _pull(a, u);
        _take(b, v);
        _mint(msg.sender, shares);
        _sync(x + u, y + v);
    }
    /// @notice Burn shares for a pro rata withdrawal rounded down in both assets.

    function leave(uint256 shares, uint256 minA, uint256 minB) external nonReentrant {
        uint256 u = shares * x / totalSupply();
        uint256 v = shares * y / totalSupply();
        require(u > 0 && v > 0 && u >= minA && v >= minB);
        _burn(msg.sender, shares);
        _sync(x - u, y - v);
        _pay(a, msg.sender, u);
        _pay(b, msg.sender, v);
    }
    /// @notice Quote net output for a gross input in base units.

    function quote(bool forward, uint256 n) public view returns (uint256) {
        (uint256 r, uint256 s) = forward ? (x, y) : (y, x);
        uint256 net = n * (10000 - FEE);
        return net * s / (r * 10000 + net);
    }
    /// @notice Set exactOut to request n output and cap input at limit. Otherwise limit is minimum output.

    function trade(bool forward, bool exactOut, uint256 n, uint256 limit, address to, uint256 expiry)
        external
        payable
        nonReentrant
        returns (uint256 spent, uint256 received)
    {
        require(block.timestamp <= expiry && n > 0 && to != address(0));
        (uint256 r, uint256 s) = forward ? (x, y) : (y, x);
        if (exactOut) {
            received = n;
            spent = Math.ceilDiv(r * n * 10000, (s - n) * (10000 - FEE));
            require(spent <= limit);
        } else {
            spent = n;
            received = quote(forward, n);
            require(received >= limit);
        }
        require(spent > 0 && received > 0 && received < s);
        address input = forward ? a : b;
        _pull(input, spent);
        uint256 cut = FEE == 30 ? spent * 5 / 10000 : 0;
        if (forward) _sync(r + spent - cut, s - received);
        else _sync(s - received, r + spent - cut);
        if (cut != 0) _pay(input, treasury, cut);
        _pay(forward ? b : a, to, received);
    }
}

contract NativeExchange {
    mapping(address => Market) public markets;
    /// @notice Create the unique native pool for an ERC-20.

    function create(address token) external returns (Market p) {
        require(address(markets[token]) == address(0));
        p = new Market(address(0), token, address(this));
        markets[token] = p;
    }
}
