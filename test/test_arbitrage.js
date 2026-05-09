const { expect } = require("chai");
const { ethers, network } = require("hardhat");

describe("FlashArbitrage Simulation - Phase 7", function () {
  let flashArbitrage;
  let owner;
  let whale;

  const AAVE_POOL_PROVIDER = ethers.getAddress("0x2f39d218133afab8f2b819b1066c7e434ad94e9e");
  const UNISWAP_V3_ROUTER = ethers.getAddress("0xe592427a0aece92de3edee1f18e0157c05861564");
  const UNISWAP_V3_QUOTER = ethers.getAddress("0xb27308f9f90d607463bb33ea1bebb41c27ce5ab6");
  const SUSHISWAP_ROUTER = ethers.getAddress("0xd9e1ce17f2641f24ae83637ab66a2cca9c378b9f");
  
  const USDC = ethers.getAddress("0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48");
  const USDC_WHALE = ethers.getAddress("0xda9ce944a37d218c3302f6b82a094844c6eceb17");

  beforeEach(async function () {
    [owner] = await ethers.getSigners();

    const FlashArbitrage = await ethers.getContractFactory("FlashArbitrage");
    flashArbitrage = await FlashArbitrage.deploy(
      AAVE_POOL_PROVIDER,
      UNISWAP_V3_ROUTER,
      UNISWAP_V3_QUOTER,
      SUSHISWAP_ROUTER
    );
    await flashArbitrage.waitForDeployment();

    await network.provider.request({
      method: "hardhat_impersonateAccount",
      params: [USDC_WHALE],
    });
    whale = await ethers.getSigner(USDC_WHALE);

    await owner.sendTransaction({
      to: USDC_WHALE,
      value: ethers.parseEther("1.0"),
    });

    // Send 1 USDC to cover minimum profit buffer/fees in simulation
    const usdcContract = await ethers.getContractAt("IERC20", USDC);
    const amountToTransfer = ethers.parseUnits("1.0", 6); 
    await usdcContract.connect(whale).transfer(await flashArbitrage.getAddress(), amountToTransfer);
  });

  it("Should fail with ArbitrageUnprofitable when net profit is negative (including gas)", async function () {
    const loanAmount = ethers.parseUnits("1000", 6);

    // This should revert because a blind 1000 USDC trade won't cover:
    // Aave Premium (0.05% = 0.5 USDC) + Gas Cost (~0.01-0.05 ETH) + 0.01 ETH Buffer
    await expect(
      flashArbitrage.requestFlashLoan(USDC, loanAmount)
    ).to.be.revertedWithCustomError(flashArbitrage, "ArbitrageUnprofitable");
    
    console.log("Simulation Result: Transaction correctly blocked due to net-unprofitability (Gas + Buffer).");
  });
});
