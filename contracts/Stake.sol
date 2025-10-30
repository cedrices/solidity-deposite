// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract Stake is Initializable,OwnableUpgradeable,UUPSUpgradeable {

    using SafeERC20 for IERC20;

    address private admin; //管理员地址


    mapping (uint256 => Pool) public pools; //质押池映射，池ID到池信息。
    mapping (uint256 => mapping(address => User)) public users; //用户映射，
    
    uint256 public poolCount; //质押池数量
    uint256 public poolLimit; //质押池数量限制

    bool public rewardPause; //领奖暂停恢复
    bool public stakePause; //质押暂停恢复
    bool public unstakePause; //解除质押暂停恢复


    uint256 public totalPoolWeight; //所有质押池的总权重
    uint256 public metaNodeRewardPerBlock; //每个区块奖励metaNode数量
    uint256 public startBlock;
    uint256 public endBlock;

    address public metaNode; //MetaNode代币地址
   
    // @dev 质押池更新事件
    event PoolUpdated(uint256 indexed pid, uint256 poolWeight, uint256 minDepositAmount, uint256 unstakeLockedBlocks);


    /**
     * @dev 质押池结构体
     */
    struct Pool {
        address stTokenAddress; //质押代币的地址。
        uint256 poolWeight; //质押池的权重，影响奖励分配。
        uint256 lastRewardBlock; //最后一次计算奖励的区块号。
        uint256 accMetaNodePerST; //每个质押代币累积的 RCC 数量。
        uint256 stTokenAmount; //池中的总质押代币量。
        uint256 minDepositAmount; //最小质押金额。
        uint256 unstakeLockedBlocks; //解除质押的锁定区块数。
        bool exists; //池是否存在。
    }

     /**
        *stAmount: 用户质押的代币数量。
        *finishedMetaNode: 已分配的 MetaNode数量。
        *pendingMetaNode: 待领取的 MetaNode 数量。
        *requests: 解质押请求列表，每个请求包含解质押数量和解锁区块。
     * @dev 用户结构体
     */
    struct User {
        uint256 stAmount; // 用户质押的代币数量。
        uint256 finishedMetaNode; // 已分配的 MetaNode数量。
        uint256 pendingMetaNode; // 待领取的 MetaNode 数量。
        Request[] requests; // 解质押请求列表，每个请求包含解质押数量和解锁区块。
    }

     struct Request {
        uint256 amount; // 解质押数量。
        uint256 unlockBlock; // 解锁区块。
    }

     /// @custom:oz-upgrades-unsafe-allow constructor 
     function initialize(address _metaNode,uint256 _startBlock,uint256 _endBlock,uint256 _metaNodeRewardPerBlock) public initializer {
        __Ownable_init(msg.sender);
        __UUPSUpgradeable_init();
        admin = msg.sender;
        metaNode = _metaNode;
        rewardPause = false;
        stakePause = false;
        unstakePause = false;
        startBlock = _startBlock == 0 ? block.number : _startBlock;
        endBlock = _endBlock == 0 ? type(uint256).max : _endBlock;
        metaNodeRewardPerBlock = _metaNodeRewardPerBlock;
        poolLimit = 10;
    }   

    //设置池子数量限制
    function setPoolLimit(uint256 _poolLimit) external onlyOwner{
        poolLimit = _poolLimit;
    }

    //设置开始区块
    function setStartBlock(uint256 _startBlock) external onlyOwner{
        startBlock = _startBlock;
    }
    
    //设置结束区块
    function setEndBlock(uint256 _endBlock) external onlyOwner{
        endBlock = _endBlock;
    }

    // 授权升级
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner{
        require(admin == msg.sender,"Not authorized");
    }

    //领奖暂停恢复
    function setRewardPause(bool _rewardPause) external onlyOwner{
        rewardPause = _rewardPause;
    }

    //质押暂停恢复
    function setStakePause(bool _stakePause) external onlyOwner{
        stakePause = _stakePause;
    }

    //解除质押暂停恢复
    function setUnstakePause(bool _unstakePause) external onlyOwner{
        unstakePause = _unstakePause;
    }
   
    //设置每个区块奖励metaNode数量
    function setMetaNodeRewardPerBlock(uint256 _metaNodeRewardPerBlock) external onlyOwner{
        metaNodeRewardPerBlock = _metaNodeRewardPerBlock;
    }
    
     /**
     * @dev 质押代币。
     * @param _pid 质押池的ID。
     * @param _amount 质押的代币数量。
     */
    function  deposit(uint256 _pid,uint256 _amount) public payable{
        Pool storage pool = pools[_pid];
        require(pool.exists, "Invalid pool ID");
        require(!stakePause, "Staking is paused");
        //获取质押代币地址
        address tokenAddress = pool.stTokenAddress;
        //如果是以太币质押，使用msg.value 作为质押金额 
        uint256 amount = _amount;
        if (tokenAddress == address(0)) {
            // ETH 池：必须发送 ETH，且金额应匹配（如果 _amount > 0）
            amount = msg.value;
        } else {
            // ERC-20 池：禁止发送 ETH
            require(msg.value == 0, "Send ETH to ERC-20 pool");
            amount = _amount;
        }
        require(amount >= pool.minDepositAmount, "Insufficient deposit amount");
         // 转移质押代币到合约中
        if (amount > 0 && tokenAddress != address(0)) {
            IERC20(tokenAddress).transferFrom(msg.sender, address(this), amount);
        }
        User storage user = users[_pid][msg.sender];
        //更新每单位metaNode累积奖励
        updatePool(_pid);
        if (user.stAmount > 0) {
            //计算上几次用户待领取的 MetaNode 数量
            uint _pendingMetaNode = pool.accMetaNodePerST * user.stAmount / (1 ether) - user.finishedMetaNode;
            user.pendingMetaNode += _pendingMetaNode;
        }
  
        // 质押逻辑实现
        user.stAmount += amount; // 更新用户质押代币数量
        user.finishedMetaNode = pool.accMetaNodePerST * user.stAmount / (1 ether); // 更新已分配的 MetaNode 数量 设置新质押的起点
        // 更新池中质押代币总量
        pool.stTokenAmount += amount;
    }

    /**
     * @dev 申请解除质押功能
     * @param _pid 质押池的ID。
     * @param _amount 解质押的代币数量。
     */
    function unstake(uint256 _pid,uint256 _amount) public{ 
        Pool storage pool = pools[_pid];
        require(pool.exists, "Invalid pool ID");
        require(_amount > 0, "Invalid amount");
        User storage user = users[_pid][msg.sender];
        require(user.stAmount > 0 && user.stAmount >= _amount, "Not enough staking token balance");
        //更新每单位metaNode累积奖励
        updatePool(_pid);
         //计算截止到当前时间当前用户金额 * 每单位metaNode累积奖励 - 已分配的 MetaNode 数量 = 待领取的 MetaNode 数量
            uint _pendingMetaNode = pool.accMetaNodePerST * user.stAmount / (1 ether) - user.finishedMetaNode;
            user.pendingMetaNode += _pendingMetaNode;
        if (_amount > 0) {
           
            user.stAmount = user.stAmount - _amount;
            pool.stTokenAmount -= _amount;
            uint256 unlockBlock = block.number + pool.unstakeLockedBlocks;
            user.requests.push(Request({
                amount: _amount,
                unlockBlock: unlockBlock
            }));
        }
        
        //更新已分配的 MetaNode 数量 设置新质押的起点
        user.finishedMetaNode = user.stAmount * pool.accMetaNodePerST / (1 ether);
    }

    /**
     * @dev 领取奖励
     * @param _pid 质押池的ID。
     */
     function claimReward(uint256 _pid) public{
        Pool storage pool = pools[_pid];
        require(pool.exists, "Invalid pool ID");
        require(!rewardPause, "Reward claiming is paused");
        User storage user = users[_pid][msg.sender];
        updatePool(_pid);
        //计算用户待领取的 MetaNode 数量
        uint256 pendingMetaNode = (user.stAmount * pool.accMetaNodePerST / (1 ether)) - user.finishedMetaNode + user.pendingMetaNode;
       
        if (pendingMetaNode > 0) {
            //重置待领取数量
            user.pendingMetaNode = 0;
            transferMetaNode(msg.sender,pendingMetaNode);
        }
        //当前用户金额对应MetaNode数量，都已经领取完毕，则将起点设置成所有金额
        user.finishedMetaNode = user.stAmount * pool.accMetaNodePerST / (1 ether);
     }
      
    function transferMetaNode(address to,uint256 amount) internal{
           uint256 balance = IERC20(metaNode).balanceOf(address(this));
           if (balance >= amount) {
               IERC20(metaNode).transfer(to, amount);
           } else {
               IERC20(metaNode).transfer(to, balance);
           }
    }   


     /**
     * @dev 提现
      */
    function withdraw(uint256 _pid) external{
        Pool storage pool = pools[_pid];
        require(pool.exists, "Invalid pool ID");
        User storage user = users[_pid][msg.sender];
        uint256 amount;
        uint256 reqNum;
        for (uint256 i = 0; i < user.requests.length; i++) {
            if (user.requests[i].unlockBlock > block.number) {
                break;
            }
            amount += user.requests[i].amount;
            reqNum ++;
        }
        require(reqNum > 0, "No unlock requests available");

        for (uint256 j = 0; j < user.requests.length - reqNum; j++) {
            user.requests[j] = user.requests[j + reqNum];
        }

        for (uint256 k = 0; k < reqNum; k++) {
            user.requests.pop();
        }

        //转移质押代币到用户
        if (amount > 0){
            address tokenAddress = pool.stTokenAddress;
            if (tokenAddress == address(0)) {
                payable(msg.sender).transfer(amount);
            } else {
                IERC20(tokenAddress).transfer(msg.sender, amount);
            }
        }
        
    }

    /**
     * @dev 创建一个新的质押池。
     * @param _stTokenAddress 质押代币的合约地址。
     * @param _poolWeight 质押池的权重。
     * @param _minDepositAmount 最小质押金额。
     * @param _unstakeLockedBlocks 解质押的锁定区块数。
     */
     function createPool(
        address _stTokenAddress,
        uint256 _poolWeight,
        uint256 _minDepositAmount,
        uint256 _unstakeLockedBlocks
    ) public onlyOwner returns (uint256) {
        require(_poolWeight > 0, "Invalid poolWeight");
        require(_minDepositAmount > 0, "Invalid minDepositAmount");
        require(_unstakeLockedBlocks > 0, "Invalid unstakeLockedBlocks");
        require(poolCount < poolLimit, "Too many pools");
        totalPoolWeight = totalPoolWeight + _poolWeight;
        pools[poolCount] = Pool({
            stTokenAddress: _stTokenAddress,
            poolWeight: _poolWeight,
            lastRewardBlock: block.number,
            accMetaNodePerST: 0,
            stTokenAmount: 0,
            minDepositAmount: _minDepositAmount,
            unstakeLockedBlocks: _unstakeLockedBlocks,
            exists: true
        });
        poolCount++;
        return poolCount;
    }
     
     /**
     * @dev 更新质押池
     * @param _pid 质押池的ID。
     * @param _poolWeight 池权重。
     * @param _minDepositAmount 最小质押金额。
     * @param _unstakeLockedBlocks 解除质押锁定区。
     */
    function setPool(
        uint256 _pid,
        uint256 _poolWeight,
        uint256 _minDepositAmount,
        uint256 _unstakeLockedBlocks
    ) public onlyOwner {
        require(pools[_pid].exists, "Invalid pool ID");
        require(_poolWeight > 0, "Invalid poolWeight");
        require(_minDepositAmount > 0, "Invalid minDepositAmount");
        totalPoolWeight = totalPoolWeight - pools[_pid].poolWeight + _poolWeight;
        pools[_pid].poolWeight = _poolWeight;
        pools[_pid].minDepositAmount = _minDepositAmount;
        pools[_pid].unstakeLockedBlocks = _unstakeLockedBlocks;
        updatePool(_pid);
        emit PoolUpdated(_pid, _poolWeight, _minDepositAmount, _unstakeLockedBlocks);
    }
 
  
    /**
     * @dev 更新质押池
     * @param _pid 质押池的ID。
     */
     function updatePool(uint256 _pid) public { 
        Pool storage pool = pools[_pid];
        if (block.number <= pool.lastRewardBlock) {
            return;
        }
        uint256 blocks = block.number - pool.lastRewardBlock;
        uint256 blockRewardPerBlock  = blocks  * metaNodeRewardPerBlock;
        uint256 metaNodeReward = blockRewardPerBlock * pool.poolWeight / totalPoolWeight; // Simplified reward calculation
        if (pool.stTokenAmount > 0) {
            pool.accMetaNodePerST += metaNodeReward * (1 ether) / pool.stTokenAmount;
        }
        
        pool.lastRewardBlock = block.number;
    }

    /**
     * @dev 获取用户信息
     * @param _pid 质押池的ID。
     * @param _user 用户地址。
     */
    function getUserInfo(uint256 _pid, address _user) public view returns (User memory) {
        return users[_pid][_user];

    }

   
 
    /**
     * @dev 获取用户请求数量
     * @param _pid 质押池的ID。
     * @param _user 用户地址。
     */
     function getUserRequestCount(uint256 _pid, address _user) public view returns (uint256) {
        return users[_pid][_user].requests.length;
    }

    
 }