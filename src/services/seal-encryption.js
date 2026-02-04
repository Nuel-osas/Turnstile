/**
 * Seal Encryption Service
 * Handles Seal SDK integration for encrypting/decrypting symmetric keys
 * Manages session keys for decryption authorization
 */

import { SealClient, SessionKey } from '@mysten/seal';
import { SuiClient } from '@mysten/sui/client';
import { Transaction } from '@mysten/sui/transactions';
import { CONFIG, MODULES } from '../config/constants.js';
import { getCurrentAddress, signPersonalMessage } from '../utils/wallet.js';
import { fromHex } from './file-crypto.js';

let sealClient = null;
let suiClient = null;

// In-memory session key cache (cleared on page reload)
let cachedSessionKey = null;
let cachedSessionKeyPackage = null;
let cachedSessionKeyAddress = null;

/**
 * Initialize Seal client
 */
export function initializeSealClient() {
    if (!sealClient) {
        suiClient = new SuiClient({ url: CONFIG.RPC_URL });
        
        sealClient = new SealClient({
            suiClient,
            serverConfigs: CONFIG.SEAL_KEY_SERVERS,
            verifyKeyServers: false, // Disabled: some key servers block CORS from localhost
        });
    }
    return sealClient;
}

/**
 * Get or create session key for decryption
 * Uses in-memory caching (persists until page reload)
 * 
 * @param {string} packageId - Package ID for access control
 * @param {string} userAddress - User's address
 * @returns {Promise<SessionKey>} Session key
 */
export async function getOrCreateSessionKey(packageId, userAddress) {
    // Check in-memory cache first
    if (cachedSessionKey && 
        cachedSessionKeyPackage === packageId && 
        cachedSessionKeyAddress === userAddress &&
        !cachedSessionKey.isExpired()) {
        return cachedSessionKey;
    }
    
    // Clear expired or mismatched cache
    if (cachedSessionKey) {
        cachedSessionKey = null;
        cachedSessionKeyPackage = null;
        cachedSessionKeyAddress = null;
    }
    
    // Create new session key
    const sessionKey = await SessionKey.create({
        address: userAddress,
        packageId: packageId,
        ttlMin: CONFIG.SESSION_KEY_TTL_MIN,
        suiClient,
    });
    
    // Get message to sign
    const message = sessionKey.getPersonalMessage();

    // User signs in wallet (shows popup)
    const signatureResult = await signPersonalMessage(message);

    if (!signatureResult.signature) {
        throw new Error('No signature found in wallet response');
    }
    
    // Seal SDK expects the signature as a base64 string (it handles decoding internally)
    // Do NOT manually decode to Uint8Array - just pass the base64 string directly
    await sessionKey.setPersonalMessageSignature(signatureResult.signature);

    // Cache in memory for reuse within same page session
    cachedSessionKey = sessionKey;
    cachedSessionKeyPackage = packageId;
    cachedSessionKeyAddress = userAddress;

    return sessionKey;
}

/**
 * Encrypt symmetric key using Seal
 * 
 * @param {Uint8Array} symmetricKeyBytes - Symmetric key bytes to encrypt
 * @param {string} sealId - Seal ID (pay station object ID)
 * @returns {Promise<Uint8Array>} Encrypted key
 */
export async function encryptSymmetricKey(symmetricKeyBytes, sealId) {
    const client = initializeSealClient();
    
    const { encryptedObject } = await client.encrypt({
        threshold: CONFIG.SEAL_THRESHOLD,
        packageId: CONFIG.PACKAGE_ID,
        id: sealId,
        data: symmetricKeyBytes,
    });
    
    return encryptedObject;
}

/**
 * Decrypt symmetric key using Seal
 * Requires a valid ObjectIdDecryptionCapability for the seal ID
 * 
 * @param {Uint8Array} encryptedKeyBytes - Encrypted symmetric key
 * @param {string} sealId - Seal ID (pay station object ID)
 * @param {string} capabilityId - Capability object ID
 * @returns {Promise<Uint8Array>} Decrypted symmetric key
 */
export async function decryptSymmetricKey(encryptedKeyBytes, sealId, capabilityId) {
    const client = initializeSealClient();
    const userAddress = getCurrentAddress();
    
    if (!userAddress) {
        throw new Error('Wallet not connected');
    }
    
    // Get or create session key (will prompt for signature if needed)
    const sessionKey = await getOrCreateSessionKey(CONFIG.PACKAGE_ID, userAddress);
    
    // Build transaction for seal_approve
    const tx = new Transaction();
    
    // Convert sealId (hex string like "0x...") to bytes for vector<u8> parameter
    const sealIdBytes = fromHex(sealId);
    
    tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_OBJECT_ID_CAPABILITY}::seal_approve`,
        arguments: [
            tx.pure.vector('u8', Array.from(sealIdBytes)),
            tx.object(capabilityId),
        ],
    });
    
    const txBytes = await tx.build({ 
        client: suiClient, 
        onlyTransactionKind: true 
    });
    
    // Decrypt using Seal SDK
    try {
        const decryptedBytes = await client.decrypt({
            data: encryptedKeyBytes,
            sessionKey,
            txBytes,
        });
        
        return decryptedBytes;
    } catch (error) {
        console.error('Seal decryption failed:', error);
        
        // Check if session expired
        if (error.message?.includes('expired') || error.message?.includes('session')) {
            // Clear expired session from memory cache
            cachedSessionKey = null;
            cachedSessionKeyPackage = null;
            cachedSessionKeyAddress = null;
            throw new Error('Session expired. Please try again to sign a new session.');
        }
        
        throw new Error('Failed to decrypt key. You may not have permission to access this content.');
    }
}

/**
 * Clear stored session key
 */
export function clearSessionKey() {
    cachedSessionKey = null;
    cachedSessionKeyPackage = null;
    cachedSessionKeyAddress = null;
}

/**
 * Get Sui client instance
 */
export function getSuiClient() {
    if (!suiClient) {
        suiClient = new SuiClient({ url: CONFIG.RPC_URL });
    }
    return suiClient;
}
