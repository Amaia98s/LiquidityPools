//SPDX-License-Identifier: MIT

pragma solidity 0.8.33;

import "./interfaces/IVRouter02.sol";
import "./interfaces/IFactory.sol";
import "../lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import "../lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";

contract SwapApp {
    using SafeERC20 for IERC20;

    address public V2Router02Address;
    address public factoryAddress;
    address public USDC;
    address public WETH;
    event SwapTokens(address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut);
    event AddLiquidity(address token0, address token1, uint256 lpTokenAmount);
    event RemoveLiquidity(address token0, address token1, uint256 lpTokenAmount);

    constructor(address V2Router02Address_, address factoryAddress_, address USDC_, address WETH_) {
        V2Router02Address = V2Router02Address_;
        factoryAddress = factoryAddress_;
        USDC = USDC_;
        WETH = WETH_;
    }

    function swapTokens(
        uint256 amountIn_,
        uint256 amountOutMin_,
        address[] memory path_,
        address to_,
        uint256 deadline_
    ) public returns (uint256) {
        IERC20(path_[0]).safeTransferFrom(msg.sender, address(this), amountIn_);
        IERC20(path_[0]).approve(V2Router02Address, amountIn_);
        uint256[] memory amountOuts =
            IVRouter02(V2Router02Address).swapExactTokensForTokens(amountIn_, amountOutMin_, path_, to_, deadline_);

        emit SwapTokens(path_[0], path_[path_.length - 1], amountIn_, amountOuts[amountOuts.length - 1]);

        return amountOuts[amountOuts.length - 1];
    }

    function addLiquidity(
        uint256 amountIn_,
        uint256 amountOutMin_,
        address[] memory path_,
        uint256 amountAMin_,
        uint256 aomuntBMIn_,
        address to_,
        uint256 deadline_
    ) external {
        //1st Swap Tokens: half of the USDC is kept, the other half is swapped to WETH
        IERC20(USDC).safeTransferFrom(msg.sender, address(this), amountIn_ / 2);
        uint256 swappedAmount = swapTokens(amountIn_ / 2, amountOutMin_, path_, address(this), deadline_);

        //2nd Add Liquidity
        IERC20(USDC).approve(V2Router02Address, amountIn_ / 2);
        IERC20(WETH).approve(V2Router02Address, swappedAmount);
        (uint256 usdcUsed, uint256 wethUsed, uint256 lpTokenAmount) = IVRouter02(V2Router02Address)
            .addLiquidity(USDC, WETH, amountIn_ / 2, swappedAmount, amountAMin_, aomuntBMIn_, to_, deadline_);

        //3rd Return the tokens the pool did not use
        if (amountIn_ / 2 > usdcUsed) IERC20(USDC).safeTransfer(msg.sender, amountIn_ / 2 - usdcUsed);
        if (swappedAmount > wethUsed) IERC20(WETH).safeTransfer(msg.sender, swappedAmount - wethUsed);

        emit AddLiquidity(USDC, WETH, lpTokenAmount);
    }

    function removeLiquidity(
        uint256 liquidityAmount_,
        uint256 amountAmin_,
        uint256 amountBmin_,
        address to_,
        uint256 deadline_
    ) external {
        //1st Take the LP tokens from the user
        address lpTokenAddress = IFactory(factoryAddress).getPair(USDC, WETH);
        IERC20(lpTokenAddress).safeTransferFrom(msg.sender, address(this), liquidityAmount_);

        //2nd Remove liquidity: USDC and WETH are sent to to_
        IERC20(lpTokenAddress).approve(V2Router02Address, liquidityAmount_);
        IVRouter02(V2Router02Address)
            .removeLiquidity(USDC, WETH, liquidityAmount_, amountAmin_, amountBmin_, to_, deadline_);

        emit RemoveLiquidity(USDC, WETH, liquidityAmount_);
    }
}
