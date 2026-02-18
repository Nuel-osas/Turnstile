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
 * Try to silently reconnect a wallet that was previously authorized.
 * Uses { silent: true } to avoid showing a popup — the wallet will only
 * return accounts if the site was previously authorized.
 * @param {Object} wallet - Wallet object
 * @returns {Object|null} Account if reconnected, null otherwise
 */
async function trySilentConnect(wallet) {
    // Check if wallet already has accounts (pre-populated for authorized sites)
    if (wallet.accounts && wallet.accounts.length > 0) {
        currentWallet = wallet;
        currentAccount = wallet.accounts[0];
        return currentAccount;
    }

    // Use silent: true to reconnect without user interaction
    try {
        const result = await wallet.features['standard:connect'].connect({ silent: true });
        const accounts = result?.accounts;
        if (accounts && accounts.length > 0) {
            currentWallet = wallet;
            currentAccount = accounts[0];
            return currentAccount;
        }
    } catch (error) {
        console.warn('Silent connect failed:', error);
    }

    return null;
}

/**
 * Auto-connect to last used wallet on page load.
 * Wallet extensions inject asynchronously, so if the wallet isn't available
 * yet, we listen for registration events and connect when it appears.
 * @param {Function} onConnected - Callback when auto-connect succeeds
 */
export async function autoConnect(onConnected) {
    const lastWalletName = localStorage.getItem('lastConnectedWallet');
    if (!lastWalletName) {
        return null;
    }

    const registry = getWallets();
    const wallets = registry.get();
    const wallet = wallets.find(w => w.name === lastWalletName);

    if (wallet) {
        const account = await trySilentConnect(wallet);
        if (account) return account;
        // connect() failed — don't remove localStorage, wallet may just need user action
        return null;
    }

    // Wallet not found yet — listen for late registration
    const unsubscribe = registry.on('register', async (...registered) => {
        const match = registered.find(w => w.name === lastWalletName);
        if (match) {
            unsubscribe();
            const account = await trySilentConnect(match);
            if (account && onConnected) {
                onConnected(account);
            }
        }
    });

    // Stop listening after 5 seconds to avoid leaking listeners
    setTimeout(() => unsubscribe(), 5000);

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
