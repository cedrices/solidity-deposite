const {ethers,deployments, upgrades} = require("hardhat");
const {expect} = require("chai");

describe("Stake test js", function () { 
    let metaNodeAddress,stakeAddress ;   
    let metaNodeContract,stakeContract;
    let deployer,user1;
    const provider = ethers.provider;
    it("should deploy the contract", async function () {
         [deployer,user1] = await ethers.getSigners();
        // 获取当前区块时间
        let block1 = await provider.getBlock("latest");
        console.log("Block 1 timestamp:", block1.timestamp);


         //部署奖励代币
         const MetaNode = await ethers.getContractFactory("MetaNode");
         metaNodeContract = await MetaNode.connect(deployer).deploy();
         await metaNodeContract.waitForDeployment();
         metaNodeAddress = await metaNodeContract.getAddress();
         console.log("MetaNode contract deployed to:", metaNodeAddress);

        //部署质押合约
        const Stake = await ethers.getContractFactory("Stake");
        stakeContract = await upgrades.deployProxy(Stake.connect(deployer), [metaNodeAddress, 0, 0, 10]);
        await stakeContract.waitForDeployment();
        stakeAddress = await stakeContract.getAddress();
        console.log("Stake contract deployed to:", stakeAddress);
        //创建池
        stakeContract.connect(deployer).createPool(
            ethers.ZeroAddress,
            100,
            50,
            20
        );
    });
    it("should stake", async function () {
        metaNodeContract.connect(deployer).approve(stakeContract.getAddress(), ethers.parseEther("1000000"));
        //质押 1 ETH
        const tx = await stakeContract.connect(user1).deposit(
            0,
            ethers.parseEther("1"),
            {
                value: ethers.parseEther("1"),
                gasLimit: 1000000
            }
        );
        console.log("Deposit transaction hash:", tx.hash);
    });
    it("should claim reward", async function () {
        //领取奖励
        const tx = await stakeContract.connect(user1).claimReward(0);
        console.log("Claim reward transaction hash:", tx.hash);
    });
    it("should unstake", async function () {
        //取消质押
        const tx = await stakeContract.connect(user1).unstake(0, ethers.parseEther("1"));
        console.log("Unstake transaction hash:", tx.hash);
          // 获取当前区块时间
        let block1 = await provider.getBlock("latest");
        console.log("Block 2 timestamp:", block1.timestamp);
    });
    it("should withdraw", async function () {
         for (let i = 0; i < 50; i++) {
            // 发起一笔交易，强制生成新区块
            const [owner] = await ethers.getSigners();
            const tx = await owner.sendTransaction({ to: owner.address, value: 1 });
            await tx.wait();
        }
        //提现
        //等待60秒，确保解锁时间到达
        setTimeout(async () => {
            // 获取当前区块时间
            let block1 = await provider.getBlock("latest");
            console.log("Block 3 timestamp:", block1.timestamp);
            const tx = await stakeContract.connect(user1).withdraw(0);
            console.log("Withdraw transaction hash:", tx.hash);
        }, 30000);
    });
});