//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract MetaNode is ERC20, Ownable {

    constructor() ERC20("MetaNode", "MNODE") Ownable(msg.sender) {
        // Initial supply can be minted here if needed
        _mint(msg.sender, 1000000 * 10 ** decimals());
    }
}
