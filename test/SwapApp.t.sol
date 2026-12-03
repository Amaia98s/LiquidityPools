//SPDX-License-Identifier: MIT

pragma solidity 0.8.33;

import "forge-std/Test.sol";
import "../src/SwapApp.sol";

interface IVRouter02Quote {
    function getAmountsOut(uint256 amountIn, address[] calldata path) external view returns (uint256[] memory amounts);
}

contract SwapAppTest is Test {
    SwapApp app;
    address uniswapV2SwapRouterAddress = 0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24;
    address USDC = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831; // USDC nativo en Arbitrum One
    address WETH = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1; // WETH en Arbitrum One
    address uniswap2Factoryaddress = 0xf1D7CC64Fb4452F05c498126312eBE29f30Fbcf9;
    address user = vm.addr(1);

    // Bloque fijo para que los tests den siempre el mismo resultado
    uint256 forkBlock = 513228000;
    uint256 amountIn = 100 * 1e6; // 100 USDC (6 decimales)

    event SwapTokens(address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut);

    function setUp() public {
        vm.createSelectFork(vm.envString("ARBITRUM_RPC_URL"), forkBlock);
        app = new SwapApp(uniswapV2SwapRouterAddress, uniswap2Factoryaddress, USDC, WETH);
        deal(USDC, user, amountIn);
    }

    function _path() internal view returns (address[] memory path_) {
        path_ = new address[](2);
        path_[0] = USDC;
        path_[1] = WETH;
    }

    function _lpToken() internal view returns (IERC20) {
        return IERC20(IFactory(uniswap2Factoryaddress).getPair(USDC, WETH));
    }

    // Añade liquidez con todo el USDC del usuario y devuelve los LP tokens recibidos
    function _addLiquidity() internal returns (uint256 lpReceived) {
        uint256 lpBefore = _lpToken().balanceOf(user);

        vm.startPrank(user);
        IERC20(USDC).approve(address(app), amountIn);
        app.addLiquidity(amountIn, 0, _path(), 0, 0, user, block.timestamp + 1 hours);
        vm.stopPrank();

        lpReceived = _lpToken().balanceOf(user) - lpBefore;
    }

    function testHasBeenDeployedCorrectly() public view {
        assert(app.V2Router02Address() == uniswapV2SwapRouterAddress);
        assert(app.factoryAddress() == uniswap2Factoryaddress);
        assert(app.USDC() == USDC);
        assert(app.WETH() == WETH);
    }

    //Swap tests

    function testSwapTokensCorrectly() public {
        address[] memory path_ = _path();
        uint256 expectedOut = IVRouter02Quote(uniswapV2SwapRouterAddress).getAmountsOut(amountIn, path_)[1];
        uint256 wethBefore = IERC20(WETH).balanceOf(user);

        vm.startPrank(user);
        IERC20(USDC).approve(address(app), amountIn);

        vm.expectEmit(address(app));
        emit SwapTokens(USDC, WETH, amountIn, expectedOut);
        app.swapTokens(amountIn, expectedOut, path_, user, block.timestamp + 1 hours);
        vm.stopPrank();

        assertEq(IERC20(USDC).balanceOf(user), 0);
        assertEq(IERC20(WETH).balanceOf(user) - wethBefore, expectedOut);
        assertGt(expectedOut, 0);
        // SwapApp no se queda con ningún token
        assertEq(IERC20(USDC).balanceOf(address(app)), 0);
        assertEq(IERC20(WETH).balanceOf(address(app)), 0);
    }

    function testSwapRevertsIfAmountOutMinTooHigh() public {
        address[] memory path_ = _path();
        uint256 expectedOut = IVRouter02Quote(uniswapV2SwapRouterAddress).getAmountsOut(amountIn, path_)[1];

        vm.startPrank(user);
        IERC20(USDC).approve(address(app), amountIn);

        vm.expectRevert("UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT");
        app.swapTokens(amountIn, expectedOut + 1, path_, user, block.timestamp + 1 hours);
        vm.stopPrank();
    }

    function testSwapRevertsIfDeadlineExpired() public {
        address[] memory path_ = _path();

        vm.startPrank(user);
        IERC20(USDC).approve(address(app), amountIn);

        vm.expectRevert("UniswapV2Router: EXPIRED");
        app.swapTokens(amountIn, 0, path_, user, block.timestamp - 1);
        vm.stopPrank();
    }

    function testSwapRevertsWithoutApproval() public {
        address[] memory path_ = _path();

        vm.startPrank(user);
        vm.expectRevert();
        app.swapTokens(amountIn, 0, path_, user, block.timestamp + 1 hours);
        vm.stopPrank();
    }

    //Add liquidity tests

    function testCanAddLiquidityCorrectly() public {
        uint256 lpReceived = _addLiquidity();

        assertGt(lpReceived, 0);
        // El usuario ha aportado su USDC (puede recibir de vuelta algún resto que la pool no usó)
        assertLt(IERC20(USDC).balanceOf(user), amountIn);
        // SwapApp no se queda con ningún token
        assertEq(IERC20(USDC).balanceOf(address(app)), 0);
        assertEq(IERC20(WETH).balanceOf(address(app)), 0);
        assertEq(_lpToken().balanceOf(address(app)), 0);
    }

    function testAddLiquidityRevertsIfSwapOutputTooLow() public {
        vm.startPrank(user);
        IERC20(USDC).approve(address(app), amountIn);

        // Pedir 2 WETH por 50 USDC es imposible
        vm.expectRevert("UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT");
        app.addLiquidity(amountIn, 2 * 1e18, _path(), 0, 0, user, block.timestamp + 1 hours);
        vm.stopPrank();
    }

    //Remove liquidity tests

    function testCanRemoveLiquidityCorrectly() public {
        uint256 lpReceived = _addLiquidity();
        uint256 usdcBefore = IERC20(USDC).balanceOf(user);
        uint256 wethBefore = IERC20(WETH).balanceOf(user);

        vm.startPrank(user);
        _lpToken().approve(address(app), lpReceived);
        app.removeLiquidity(lpReceived, 0, 0, user, block.timestamp + 1 hours);
        vm.stopPrank();

        assertEq(_lpToken().balanceOf(user), 0);
        assertGt(IERC20(USDC).balanceOf(user), usdcBefore);
        assertGt(IERC20(WETH).balanceOf(user), wethBefore);
        // SwapApp no se queda con ningún token
        assertEq(_lpToken().balanceOf(address(app)), 0);
        assertEq(IERC20(USDC).balanceOf(address(app)), 0);
        assertEq(IERC20(WETH).balanceOf(address(app)), 0);
    }

    function testRemoveLiquidityRevertsWithoutApproval() public {
        uint256 lpReceived = _addLiquidity();

        vm.startPrank(user);
        vm.expectRevert();
        app.removeLiquidity(lpReceived, 0, 0, user, block.timestamp + 1 hours);
        vm.stopPrank();
    }
}
