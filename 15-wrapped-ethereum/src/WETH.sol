// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title WETH - Wrapped Ether
/// @notice Wraps ETH into an ERC20 token (WETH) at a 1:1 rate.
/// @dev Depositing ETH mints WETH; withdrawing burns WETH and returns ETH.
///      ETH itself is not an ERC20 token, so DeFi protocols use WETH instead.
contract WETH {
    string public name = "Wrapped Ether";
    string public symbol = "WETH";
    uint8 public decimals = 18;

    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Deposit(address indexed dst, uint256 wad);
    event Withdrawal(address indexed src, uint256 wad);

    error WETH__InsufficientBalance();
    error WETH__InsufficientAllowance();
    error WETH__TransferFailed();

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    /// @notice Sending ETH directly to the contract deposits it.
    receive() external payable {
        deposit();
    }

    /// @notice Deposit ETH and receive the same amount of WETH.
    function deposit() public payable {
        balanceOf[msg.sender] += msg.value;
        emit Deposit(msg.sender, msg.value);
    }

    /// @notice Burn WETH and receive the same amount of ETH back.
    function withdraw(uint256 wad) public {
        if (balanceOf[msg.sender] < wad) {
            revert WETH__InsufficientBalance();
        }
        balanceOf[msg.sender] -= wad;
        (bool success, ) = payable(msg.sender).call{value: wad}("");
        if (!success) {
            revert WETH__TransferFailed();
        }
        emit Withdrawal(msg.sender, wad);
    }

    /// @notice Total WETH supply always equals the ETH held by this contract.
    function totalSupply() public view returns (uint256) {
        return address(this).balance;
    }

    function approve(address spender, uint256 value) public returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) public returns (bool) {
        return transferFrom(msg.sender, to, value);
    }

    function transferFrom(address from, address to, uint256 value) public returns (bool) {
        if (balanceOf[from] < value) {
            revert WETH__InsufficientBalance();
        }
        if (from != msg.sender && allowance[from][msg.sender] != type(uint256).max) {
            if (allowance[from][msg.sender] < value) {
                revert WETH__InsufficientAllowance();
            }
            allowance[from][msg.sender] -= value;
        }
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
        return true;
    }
}
