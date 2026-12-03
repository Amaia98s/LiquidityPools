# LiquidityPools: swaps y liquidez en Uniswap V2

Contrato que permite intercambiar tokens y **aportar o retirar liquidez** en el pool USDC/WETH de **Uniswap V2** con una sola transacción. Construido con [Foundry](https://getfoundry.sh) y [OpenZeppelin](https://openzeppelin.com/contracts), y probado sobre un fork de **Arbitrum One**.

## ¿Qué es un pool de liquidez?

Uniswap no tiene un libro de órdenes: los intercambios se hacen contra **pools** que guardan dos tokens (aquí USDC y WETH). Quien aporta los dos tokens al pool recibe **LP tokens**, que representan su parte del pool y le dan derecho a una porción de las comisiones de cada swap. Al devolver los LP tokens, recupera su parte de USDC y WETH.

Para aportar liquidez hay que depositar los dos tokens en la proporción actual del pool. `SwapApp` simplifica esto: el usuario solo aporta **USDC** y el contrato se encarga del resto.

## El contrato: `SwapApp.sol`

| Función | Qué hace |
|---|---|
| `swapTokens(amountIn, amountOutMin, path, to, deadline)` | Intercambia `amountIn` del primer token de `path` por el último y envía el resultado a `to`. |
| `addLiquidity(amountIn, amountOutMin, path, amountAMin, amountBMin, to, deadline)` | Recibe `amountIn` USDC, cambia la mitad por WETH y aporta ambos al pool. Los LP tokens van a `to` y lo que el pool no use se devuelve al usuario. |
| `removeLiquidity(liquidity, amountAMin, amountBMin, to, deadline)` | Recoge los LP tokens del usuario, retira la liquidez y envía el USDC y el WETH a `to`. |

**Constructor:** `SwapApp(router, factory, USDC, WETH)`. La *factory* de Uniswap se usa para encontrar la dirección del pool (y de su LP token).

**Eventos:** `SwapTokens`, `AddLiquidity` y `RemoveLiquidity`.

### Flujo de `addLiquidity`

```mermaid
flowchart LR
    U[Usuario<br/>100 USDC] -->|50 USDC| P[Pool USDC/WETH]
    U -->|50 USDC| S[Swap en Uniswap]
    S -->|WETH| P
    P -->|LP tokens| U
```

### Protecciones

- **`amountOutMin`:** si el swap daría menos tokens de los indicados, la transacción revierte (protección contra *slippage*).
- **`amountAMin` / `amountBMin`:** mínimos aceptables al aportar o retirar liquidez.
- **`deadline`:** la transacción revierte si se ejecuta después de esa fecha.
- **`SafeERC20`:** transferencias seguras también con tokens que no devuelven `bool`.
- `SwapApp` **nunca se queda con tokens**: los tests lo comprueban después de cada operación.

Antes de usar `addLiquidity` o `swapTokens` el usuario tiene que hacer `approve` del USDC a `SwapApp`; para `removeLiquidity`, `approve` de los LP tokens.

## Tests

Los tests se ejecutan sobre un **fork de Arbitrum One** en un bloque fijo: se usa el Uniswap V2 real con su liquidez real, pero en local y sin gastar dinero.

`test/SwapApp.t.sol` incluye 9 tests:

- **Despliegue:** direcciones del router, la factory, USDC y WETH.
- **Swap:** intercambio correcto de 100 USDC por WETH, y rechazo si `amountOutMin` es demasiado alto, si ha pasado el `deadline` o si falta el `approve`.
- **Añadir liquidez:** el usuario recibe LP tokens y `SwapApp` no se queda nada; rechazo si el swap interno no alcanza el mínimo.
- **Retirar liquidez:** el usuario devuelve sus LP tokens y recupera USDC y WETH; rechazo si falta el `approve`.

## Uso

Requiere [Foundry](https://book.getfoundry.sh/getting-started/installation) y una URL de RPC de Arbitrum One. Puedes conseguir una gratis en [Alchemy](https://www.alchemy.com) o usar la pública `https://arb1.arbitrum.io/rpc`, que es más lenta.

```bash
git clone --recursive https://github.com/Amaia98s/LiquidityPools.git
cd LiquidityPools
```

Crea un archivo `.env` en la raíz del proyecto (ya está en el `.gitignore`, **nunca lo subas**):

```bash
ARBITRUM_RPC_URL=https://arb-mainnet.g.alchemy.com/v2/<TU_CLAVE>
```

Y ejecuta:

```bash
forge build
forge test -vvv
```

Foundry lee el `.env` automáticamente. En GitHub Actions, la URL se guarda como *secret* del repositorio con el mismo nombre.

## Tecnologías

Solidity 0.8.33 · Foundry · OpenZeppelin Contracts (IERC20, SafeERC20) · Uniswap V2 · Arbitrum One
