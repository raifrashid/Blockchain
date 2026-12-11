// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// SimpleStorage — aik value store karta hai, user update kar sakta hai,
// aur har change par event emit hota hai.
contract SimpleStorage {
    uint256 private storedValue;

    event ValueChanged(uint256 newValue);

    function store(uint256 _value) public {
        storedValue = _value;
        emit ValueChanged(_value);
    }

    function retrieve() public view returns (uint256) {
        return storedValue;
    }
}
