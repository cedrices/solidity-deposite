const { deployments,upgrades,ethers, } = require("hardhat");
module.exports  = async ({ getNamedAccounts, deployments }) => {
    const [deployer] = await ethers.getSigners();
    console.log("Deploying contracts with the account:", deployer.address);

    const MetaNode = await ethers.getContractFactory("MetaNode");
    const metaNode = await MetaNode.connect(deployer).deploy();
    await metaNode.waitForDeployment();
    console.log("MetaNode deployed to:", await metaNode.getAddress());

};

module.exports.tags = ["DeployMetaNode"];