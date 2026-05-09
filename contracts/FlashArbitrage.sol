// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title FlashArbitrage
 * @dev Base contract for Flash Loan Arbitrage using Aave V3 as the provider.
 * This contract targets Uniswap V3 and SushiSwap for arbitrage opportunities.
 */

// ERC20 Interface for token operations
interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address recipient, uint256 amount) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
}

// Uniswap V3 SwapRouter Interface
interface ISwapRouter {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}

// Uniswap V3 Quoter Interface
interface IQuoter {
    function quoteExactInputSingle(
        address tokenIn,
        address tokenOut,
        uint24 fee,
        uint256 amountIn,
        uint160 sqrtPriceLimitX96
    ) external returns (uint256 amountOut);
}

// SushiSwap (Uniswap V2) Router Interface
interface IUniswapV2Router02 {
    function getAmountsOut(uint amountIn, address[] calldata path) external view returns (uint[] memory amounts);
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
}

// Aave V3 Interfaces
interface IPool {
    function flashLoanSimple(
        address receiverAddress,
        address asset,
        uint256 amount,
        bytes calldata params,
        uint16 referralCode
    ) external;
}

interface IPoolAddressesProvider {
    function getPool() external view returns (address);
}

interface IFlashLoanSimpleReceiver {
    function executeOperation(
        address asset,
        uint256 amount,
        uint256 premium,
        address initiator,
        bytes calldata params
    ) external returns (bool);

    function ADDRESSES_PROVIDER() external view returns (address);

    function POOL() external view returns (address);
}

/**
 * @dev FlashArbitrage contract inheriting from IFlashLoanSimpleReceiver logic.
 */
contract FlashArbitrage {
    // Aave V3 Immutable variables
    IPoolAddressesProvider public immutable ADDRESSES_PROVIDER;
    IPool public immutable POOL;

    // DEX Router Immutables
    ISwapRouter public immutable uniswapV3Router;
    IQuoter public immutable uniswapV3Quoter;
    IUniswapV2Router02 public immutable sushiswapRouter;

    // Gas & Profit constants
    uint256 public constant GAS_ESTIMATE = 500000;
    uint256 public constant MIN_PROFIT_BUFFER = 0.01 ether;

    address public owner;

    // Custom Errors
    error ArbitrageUnprofitable();

    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner can call this function");
        _;
    }

    constructor(
        address _addressProvider,
        address _uniswapV3Router,
        address _uniswapV3Quoter,
        address _sushiswapRouter
    ) {
        ADDRESSES_PROVIDER = IPoolAddressesProvider(_addressProvider);
        POOL = IPool(IPoolAddressesProvider(_addressProvider).getPool());
        uniswapV3Router = ISwapRouter(_uniswapV3Router);
        uniswapV3Quoter = IQuoter(_uniswapV3Quoter);
        sushiswapRouter = IUniswapV2Router02(_sushiswapRouter);
        owner = msg.sender;
    }

    /**
     * @dev Initiates a flash loan request to Aave V3.
     */
    function requestFlashLoan(address _asset, uint256 _amount) public onlyOwner {
        address receiverAddress = address(this);
        bytes memory params = ""; 
        uint16 referralCode = 0;

        POOL.flashLoanSimple(
            receiverAddress,
            _asset,
            _amount,
            params,
            referralCode
        );
    }

    /**
     * @dev Callback function from Aave after the flash loan is received.
     * This is where the arbitrage logic happens.
     */
    function executeOperation(
        address asset,
        uint256 amount,
        uint256 premium,
        address /* initiator */,
        bytes calldata /* params */
    ) external returns (bool) {
        require(msg.sender == address(POOL), "Caller must be Aave Pool");

        address assetY = (asset == 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48) 
            ? 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2 
            : 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;

        // --- PHASE 7: MULTI-ROUTER QUOTES & GAS-ADJUSTED PROFIT ---
        
        // Step 1: Compare Route 1 (UniV3 -> Sushi) vs Route 2 (Sushi -> UniV3)
        // For this sniper, we calculate which DEX offers more Asset Y for our borrowed Asset X
        uint256 uniV3OutputY = _getUniswapQuote(asset, assetY, 3000, amount);
        uint256 sushiOutputY = _getSushiQuote(asset, assetY, amount);

        address firstRouter;
        address secondRouter;
        uint256 amountYFromFirst;
        uint256 expectedFinalAssetX;

        if (uniV3OutputY > sushiOutputY) {
            // Route: UniV3 -> Sushi
            firstRouter = address(uniswapV3Router);
            secondRouter = address(sushiswapRouter);
            amountYFromFirst = uniV3OutputY;
            expectedFinalAssetX = _getSushiQuote(assetY, asset, amountYFromFirst);
        } else {
            // Route: Sushi -> UniV3
            firstRouter = address(sushiswapRouter);
            secondRouter = address(uniswapV3Router);
            amountYFromFirst = sushiOutputY;
            expectedFinalAssetX = _getUniswapQuote(assetY, asset, 3000, amountYFromFirst);
        }

        // Step 2: Net-Profit Filter (Includes Aave Premium + Gas Cost + Buffer)
        uint256 amountToRepay = amount + premium;
        uint256 totalGasCost = GAS_ESTIMATE * tx.gasprice;
        
        if (expectedFinalAssetX < (amountToRepay + totalGasCost + MIN_PROFIT_BUFFER)) {
            revert ArbitrageUnprofitable();
        }

        // --- DYNAMIC EXECUTION PHASE ---
        
        // --- STEP A: Swap Asset X for Asset Y on First Router ---
        IERC20(asset).approve(firstRouter, amount);
        
        if (firstRouter == address(uniswapV3Router)) {
            _swapUniswap(asset, assetY, 3000, amount);
        } else {
            _swapSushi(asset, assetY, amount);
        }

        // --- STEP B: Swap Asset Y for Asset X on Second Router ---
        uint256 assetYBalance = IERC20(assetY).balanceOf(address(this));
        IERC20(assetY).approve(secondRouter, assetYBalance);
        
        if (secondRouter == address(uniswapV3Router)) {
            _swapUniswap(assetY, asset, 3000, assetYBalance);
        } else {
            _swapSushi(assetY, asset, assetYBalance);
        }

        // --- STEP C: Final Safety Check & Repayment ---
        uint256 finalBalanceAssetX = IERC20(asset).balanceOf(address(this));
        if (finalBalanceAssetX < amountToRepay) {
            revert ArbitrageUnprofitable();
        }

        IERC20(asset).approve(address(POOL), amountToRepay);

        return true;
    }

    // --- INTERNAL DEX UTILITIES ---

    function _getUniswapQuote(address _tokenIn, address _tokenOut, uint24 _fee, uint256 _amountIn) internal returns (uint256) {
        return uniswapV3Quoter.quoteExactInputSingle(_tokenIn, _tokenOut, _fee, _amountIn, 0);
    }

    function _getSushiQuote(address _tokenIn, address _tokenOut, uint256 _amountIn) internal view returns (uint256) {
        address[] memory path = new address[](2);
        path[0] = _tokenIn;
        path[1] = _tokenOut;
        uint[] memory amounts = sushiswapRouter.getAmountsOut(_amountIn, path);
        return amounts[1];
    }

    function _swapUniswap(address _tokenIn, address _tokenOut, uint24 _fee, uint256 _amountIn) internal {
        ISwapRouter.ExactInputSingleParams memory params = ISwapRouter.ExactInputSingleParams({
            tokenIn: _tokenIn,
            tokenOut: _tokenOut,
            fee: _fee,
            recipient: address(this),
            deadline: block.timestamp,
            amountIn: _amountIn,
            amountOutMinimum: 0,
            sqrtPriceLimitX96: 0
        });
        uniswapV3Router.exactInputSingle(params);
    }

    function _swapSushi(address _tokenIn, address _tokenOut, uint256 _amountIn) internal {
        address[] memory path = new address[](2);
        path[0] = _tokenIn;
        path[1] = _tokenOut;
        sushiswapRouter.swapExactTokensForTokens(_amountIn, 0, path, address(this), block.timestamp);
    }

    function withdraw(address _token) external onlyOwner {
        uint256 balance = IERC20(_token).balanceOf(address(this));
        IERC20(_token).transfer(owner, balance);
    }

    receive() external payable {}
}
