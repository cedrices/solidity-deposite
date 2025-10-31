require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config();
require("@openzeppelin/hardhat-upgrades");
require("solidity-coverage");
require("hardhat-deploy");
require("hardhat-gas-reporter")

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: "0.8.28",
  networks: {
    hardhat: {
      chainId: 31337,
    },
    sepolia: {
      url: process.env.SEPOLIA_URL,
      accounts: [process.env.PRIVATE_KEY],
      chainId: 11155111,
    },
  },
  gasReporter: {
    enabled: true,
    currency: 'USD',
    gasPrice: 20, // 单位：gwei
    coinmarketcap: process.env.CMC_API_KEY, // 可选：获取实时 ETH 价格
    token: 'ETH', // 或 'MATIC' 等
    showTimeSpent: true,
    excludeContracts: ['MockERC20'], // 可选：排除某些合约
    src: './contracts' // 可选：指定合约路径
  },
};
