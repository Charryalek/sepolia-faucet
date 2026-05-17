// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title SepoliaFaucet
 * @notice Dispenses test ETH on the Sepolia testnet.
 * @dev Deploy this contract on Sepolia and fund it with test ETH.
 *      Anyone may request a drip once per cooldown period.
 *      The owner can adjust the drip amount, cooldown, and withdraw funds.
 */
contract SepoliaFaucet {

    // ──────────────────────────────────────────────
    //  State
    // ──────────────────────────────────────────────

    address public owner;

    /// @notice How much ETH is sent per drip (default 0.05 ETH)
    uint256 public dripAmount = 0.05 ether;

    /// @notice Seconds a wallet must wait between drips (default 24 h)
    uint256 public cooldown = 24 hours;

    /// @notice Timestamp of the last drip for each address
    mapping(address => uint256) public lastDrip;

    // ──────────────────────────────────────────────
    //  Events
    // ──────────────────────────────────────────────

    event Drip(address indexed recipient, uint256 amount, uint256 timestamp);
    event FundsDeposited(address indexed sender, uint256 amount);
    event DripAmountUpdated(uint256 oldAmount, uint256 newAmount);
    event CooldownUpdated(uint256 oldCooldown, uint256 newCooldown);
    event Withdrawn(address indexed to, uint256 amount);

    // ──────────────────────────────────────────────
    //  Errors
    // ──────────────────────────────────────────────

    error OnlyOwner();
    error CooldownNotElapsed(uint256 remaining);
    error InsufficientFaucetBalance(uint256 available, uint256 required);
    error TransferFailed();
    error ZeroAmount();
    error InvalidCooldown();

    // ──────────────────────────────────────────────
    //  Modifiers
    // ──────────────────────────────────────────────

    modifier onlyOwner() {
        if (msg.sender != owner) revert OnlyOwner();
        _;
    }

    // ──────────────────────────────────────────────
    //  Constructor
    // ──────────────────────────────────────────────

    constructor() {
        owner = msg.sender;
    }

    // ──────────────────────────────────────────────
    //  Core — request drip
    // ──────────────────────────────────────────────

    /**
     * @notice Request a drip of test ETH.
     * @dev Reverts if the cooldown has not elapsed or the faucet is dry.
     */
    function requestDrip() external {
        // --- cooldown check ---
        uint256 elapsed = block.timestamp - lastDrip[msg.sender];
        if (elapsed < cooldown) {
            revert CooldownNotElapsed(cooldown - elapsed);
        }

        // --- balance check ---
        uint256 available = address(this).balance;
        if (available < dripAmount) {
            revert InsufficientFaucetBalance(available, dripAmount);
        }

        // --- state update before transfer (CEI pattern) ---
        lastDrip[msg.sender] = block.timestamp;

        // --- transfer ---
        (bool success, ) = payable(msg.sender).call{value: dripAmount}("");
        if (!success) revert TransferFailed();

        emit Drip(msg.sender, dripAmount, block.timestamp);
    }

    // ──────────────────────────────────────────────
    //  View helpers
    // ──────────────────────────────────────────────

    /**
     * @notice Seconds until `addr` may request the next drip.
     *         Returns 0 if they are eligible right now.
     */
    function timeUntilNextDrip(address addr) external view returns (uint256) {
        uint256 elapsed = block.timestamp - lastDrip[addr];
        if (elapsed >= cooldown) return 0;
        return cooldown - elapsed;
    }

    /// @notice Current balance of the faucet in wei.
    function balance() external view returns (uint256) {
        return address(this).balance;
    }

    // ──────────────────────────────────────────────
    //  Owner admin
    // ──────────────────────────────────────────────

    /**
     * @notice Update the amount dispensed per drip.
     * @param newAmount New drip amount in wei (must be > 0).
     */
    function setDripAmount(uint256 newAmount) external onlyOwner {
        if (newAmount == 0) revert ZeroAmount();
        emit DripAmountUpdated(dripAmount, newAmount);
        dripAmount = newAmount;
    }

    /**
     * @notice Update the cooldown period between drips.
     * @param newCooldown New cooldown in seconds (must be >= 1 minute).
     */
    function setCooldown(uint256 newCooldown) external onlyOwner {
        if (newCooldown < 1 minutes) revert InvalidCooldown();
        emit CooldownUpdated(cooldown, newCooldown);
        cooldown = newCooldown;
    }

    /**
     * @notice Withdraw ETH from the faucet to any address.
     * @param to      Recipient address.
     * @param amount  Amount in wei (0 = withdraw everything).
     */
    function withdraw(address payable to, uint256 amount) external onlyOwner {
        uint256 toSend = (amount == 0) ? address(this).balance : amount;
        if (toSend > address(this).balance)
            revert InsufficientFaucetBalance(address(this).balance, toSend);

        (bool success, ) = to.call{value: toSend}("");
        if (!success) revert TransferFailed();
        emit Withdrawn(to, toSend);
    }

    /**
     * @notice Transfer ownership of the faucet.
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Zero address");
        owner = newOwner;
    }

    // ──────────────────────────────────────────────
    //  Receive ETH (fund the faucet)
    // ──────────────────────────────────────────────

    receive() external payable {
        emit FundsDeposited(msg.sender, msg.value);
    }

    fallback() external payable {
        emit FundsDeposited(msg.sender, msg.value);
    }
}
