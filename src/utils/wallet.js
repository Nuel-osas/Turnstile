/**
 * Wallet Management Utilities
 * Handles wallet connection, disconnection, and wallet selection
 */

import { getWallets } from '@mysten/wallet-standard';

let currentWallet = null;
let currentAccount = null;

/**
 * Get list of available wallets
 */
export function getAvailableWallets() {
    const wallets = getWallets().get();
    return wallets;
}

/**
 * Connect to a wallet
 * @param {Object} wallet - Wallet object from getWallets()
 * @returns {Promise<Object>} Connected account
 */
export async function connectWallet(wallet) {
    try {
        // Request connection
        const result = await wallet.features['standard:connect'].connect();

        // Handle different response formats
        let accounts;
        if (result.accounts) {
            accounts = result.accounts;
        } else if (Array.isArray(result)) {
            accounts = result;
        } else {
            accounts = [result];
        }
        
        if (!accounts || accounts.length === 0) {
            throw new Error('No accounts found');
        }
        
        currentWallet = wallet;
        currentAccount = accounts[0];

        // Save to localStorage
        localStorage.setItem('lastConnectedWallet', wallet.name);
        
        return currentAccount;
    } catch (error) {
        console.error('Failed to connect wallet:', error);
        throw error;
    }
}

/**
 * Disconnect current wallet
 */
export async function disconnectWallet() {
    if (currentWallet && currentWallet.features['standard:disconnect']) {
        try {
            await currentWallet.features['standard:disconnect'].disconnect();
        } catch (error) {
            console.error('Error disconnecting wallet:', error);
        }
    }
    
    currentWallet = null;
    currentAccount = null;
    localStorage.removeItem('lastConnectedWallet');
}

/**
 * Get current connected wallet
 */
export function getCurrentWallet() {
    return currentWallet;
}

/**
 * Get current connected account
 */
export function getCurrentAccount() {
    return currentAccount;
}

/**
 * Get current account address
 */
export function getCurrentAddress() {
    return currentAccount?.address || null;
}

/**
 * Check if wallet is connected
 */
export function isWalletConnected() {
    return currentWallet !== null && currentAccount !== null;
}

/**
 * Auto-connect to last used wallet on page load
 */
export async function autoConnect() {
    const lastWalletName = localStorage.getItem('lastConnectedWallet');
    if (!lastWalletName) {
        return null;
    }
    
    const wallets = getAvailableWallets();
    const wallet = wallets.find(w => w.name === lastWalletName);
    
    if (wallet) {
        try {
            return await connectWallet(wallet);
        } catch (error) {
            console.warn('Failed to auto-connect:', error);
            localStorage.removeItem('lastConnectedWallet');
            return null;
        }
    }
    
    return null;
}

/**
 * Sign a personal message
 * @param {string|Uint8Array} message - Message to sign
 * @returns {Promise<Object>} Signature result with signature and bytes
 */
export async function signPersonalMessage(message) {
    if (!currentWallet || !currentAccount) {
        throw new Error('Wallet not connected');
    }
    
    // Convert message to bytes if it's a string, otherwise use as-is
    const messageBytes = typeof message === 'string' 
        ? new TextEncoder().encode(message)
        : message;
    
    const result = await currentWallet.features['sui:signPersonalMessage'].signPersonalMessage({
        message: messageBytes,
        account: currentAccount,
    });

    // Return the full result object (Seal SDK needs signature and bytes)
    return result;
}

/**
 * Sign and execute a transaction
 * @param {Object} transaction - Transaction object
 * @param {Object} suiClient - SuiClient instance
 * @returns {Promise<Object>} Transaction result
 */
export async function signAndExecuteTransaction(transaction, suiClient) {
    if (!currentWallet || !currentAccount) {
        throw new Error('Wallet not connected');
    }
    
    const result = await currentWallet.features['sui:signAndExecuteTransactionBlock']
        .signAndExecuteTransactionBlock({
            transactionBlock: transaction,
            account: currentAccount,
            chain: 'sui:mainnet',
        });

    // Wait for transaction and fetch full response with effects
    const txResponse = await suiClient.waitForTransaction({
        digest: result.digest,
        options: { showEffects: true },
    });

    return txResponse;
}
