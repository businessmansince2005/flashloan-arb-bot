const hre = require("hardhat");

async function main() {
  console.log("Starting deployment of FlashArbitrage contract...");

  const AAVE_POOL_ADDRESSES_PROVIDER = "0x2f39d218133AFaB8F2B819B1066c7E434Ad94E9e";
  const UNISWAP_V3_ROUTER = "0xE592427A0AEce92De3Edee1F18E0157C05861564";
  const SUSHISWAP_ROUTER = "0xd9e1cE17f2641f24aE83637ab66a2cca9C378B9F";

  const FlashArbitrage = await hre.ethers.getContractFactory("FlashArbitrage");
  
  const flashArbitrage = await FlashArbitrage.deploy(
    AAVE_POOL_ADDRESSES_PROVIDER,
    UNISWAP_V3_ROUTER,
    SUSHISWAP_ROUTER
  );

  await flashArbitrage.deployed();

  console.log(`FlashArbitrage deployed to: ${flashArbitrage.address}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
