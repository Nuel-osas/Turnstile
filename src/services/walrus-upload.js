/**
 * Walrus Upload Service
 * Handles uploading encrypted packages to Walrus storage
 */

import { SuiClient } from '@mysten/sui/client';
import { WalrusClient } from '@mysten/walrus';
import { getCurrentWallet, getCurrentAccount } from '../utils/wallet.js';
import { CONFIG } from '../config/constants.js';

/**
 * Creates a signer wrapper that implements the Sui SDK Signer interface
 * Required by the Walrus SDK for signing transactions
 * @param {Object} wallet - The wallet instance
 * @param {Object} account - The account object
 * @returns {Object} Signer interface compatible with Sui SDK
 */
function createSigner(wallet, account) {
    return {
        toSuiAddress() {
            return account.address;
        },
        getPublicKey() {
            return account.publicKey;
        },
        async signAndExecuteTransaction({ transaction, client }) {
            // Set sender if not already set
            transaction.setSenderIfNotSet(account.address);

            // Build the transaction to get bytes
            const bytes = await transaction.build({ client });

            // Sign the transaction bytes using the wallet
            const { signature } = await wallet.features['sui:signTransaction'].signTransaction({
                transaction: {
                    toJSON: async () => {
                        return await transaction.toJSON({ client, supportedIntents: [] });
                    }
                },
                account,
                chain: 'sui:mainnet',
            });

            // Execute the signed transaction
            const result = await client.executeTransactionBlock({
                transactionBlock: bytes,
                signature,
                options: {
                    showEffects: true,
                    showObjectChanges: true,
                    showBalanceChanges: true,
                },
            });

            // Transform effects.created and effects.mutated to changedObjects format
            if (result.effects && !result.effects.changedObjects && (result.effects.created || result.effects.mutated)) {
                result.effects.changedObjects = [];

                if (result.effects.created) {
                    result.effects.created.forEach(obj => {
                        result.effects.changedObjects.push({
                            id: obj.reference.objectId,
                            idOperation: 'Created',
                            ...obj
                        });
                    });
                }

                if (result.effects.mutated) {
                    result.effects.mutated.forEach(obj => {
                        result.effects.changedObjects.push({
                            id: obj.reference.objectId,
                            idOperation: 'Mutated',
                            ...obj
                        });
                    });
                }
            }

            return {
                digest: result.digest,
                effects: result.effects,
                objectChanges: result.objectChanges,
                balanceChanges: result.balanceChanges,
            };
        },
    };
}

/**
 * Upload an encrypted package to Walrus storage
 * @param {Object} encryptedPackage - The encrypted package object
 * @param {string} encryptedPackage.version - Package version
 * @param {string} encryptedPackage.payStationId - Pay station ID
 * @param {string} encryptedPackage.encryptedFile - Base64 encoded encrypted file
 * @param {string} encryptedPackage.encryptedKey - Base64 encoded encrypted key
 * @param {string} encryptedPackage.iv - Base64 encoded IV
 * @returns {Promise<{objectId: string, blobId: string, expiryEpoch: number}>} Upload result
 */
export async function uploadEncryptedToWalrus(encryptedPackage) {
    const wallet = getCurrentWallet();
    const account = getCurrentAccount();

    if (!wallet || !account) {
        throw new Error('Wallet not connected');
    }

    // Convert package to JSON string, then to bytes
    const packageJson = JSON.stringify(encryptedPackage, null, 2);
    const encoder = new TextEncoder();
    const data = encoder.encode(packageJson);

    // Create Walrus client with upload relay and extended timeout
    const walrusClient = new WalrusClient({
        network: CONFIG.WALRUS.NETWORK,
        suiRpcUrl: CONFIG.RPC_URL,
        uploadRelay: {
            host: CONFIG.WALRUS.UPLOAD_RELAY,
            timeout: 5 * 60 * 1000, // 5 minute timeout (SDK default is 30s)
            sendTip: {
                max: 10_000_000, // 0.01 SUI max tip
            },
        },
        storageNodeClientOptions: {
            timeout: 5 * 60 * 1000, // 5 minute timeout (SDK default is 30s)
        },
    });

    // Create signer wrapper
    const signer = createSigner(wallet, account);

    // Build attributes for the blob
    const attributes = {
        [CONFIG.WALRUS.CONTENT_TYPE_ATTRIBUTE]: 'application/json',
        [CONFIG.WALRUS.ENCRYPTED_ATTRIBUTE]: 'true',
        [CONFIG.WALRUS.PAY_STATION_ATTRIBUTE]: encryptedPackage.payStationId,
        [CONFIG.WALRUS.VERSION_ATTRIBUTE]: encryptedPackage.version,
    };

    // Upload blob to Walrus (deletable to allow owner to remove later)
    // Retry once on transient failures (timeout, blob-not-found in effects)
    const epochs = CONFIG.WALRUS.EPOCHS;
    const writeBlobOpts = {
        blob: data,
        deletable: true,
        epochs: epochs,
        signer,
        attributes,
    };

    let result;
    try {
        result = await walrusClient.writeBlob(writeBlobOpts);
    } catch (firstError) {
        const msg = firstError.message || '';
        const isRetryable = firstError.name === 'TimeoutError' ||
            msg.includes('timed out') ||
            msg.includes('Blob object not found');
        if (!isRetryable) throw firstError;

        // Single retry after a brief pause
        await new Promise(r => setTimeout(r, 2000));
        result = await walrusClient.writeBlob(writeBlobOpts);
    }

    // Extract the blob object - SDK may return different structures
    let blobObject = result.blobObject;
    let blobId = result.blobId;

    if (!blobObject && result.newlyCreatedBlobs?.[0]?.blobObject) {
        blobObject = result.newlyCreatedBlobs[0].blobObject;
    }
    if (!blobObject && result.newlyCreated?.blobObject) {
        blobObject = result.newlyCreated.blobObject;
    }
    if (!blobObject && result.alreadyCertified?.blobObject) {
        blobObject = result.alreadyCertified.blobObject;
        blobId = result.alreadyCertified.blobId;
    }

    if (!blobObject) {
        throw new Error('Failed to get blob object from upload result.');
    }

    const objectId = blobObject.id?.id || blobObject.id;
    blobId = blobId || blobObject.blobId;

    return {
        objectId: objectId,
        blobId: blobId,
        expiryEpoch: blobObject.storage?.end_epoch || blobObject.endEpoch,
    };
}

/**
 * Generate a shareable decrypt URL for a blob
 * @param {string} objectId - The Walrus blob object ID
 * @returns {string} The shareable decrypt URL
 */
export function generateDecryptUrl(objectId) {
    return `${window.location.origin}/?access=${objectId}`;
}

/**
 * Delete a Walrus blob by burning it
 * Uses blob::burn which works for any blob owned by the user
 * @param {string} blobObjectId - The Walrus blob object ID to delete
 * @returns {Promise<{digest: string}>} Transaction result
 */
export async function deleteWalrusBlob(blobObjectId) {
    const wallet = getCurrentWallet();
    const account = getCurrentAccount();

    if (!wallet || !account) {
        throw new Error('Wallet not connected');
    }

    try {
        // Create Walrus client to get package ID
        const walrusClient = new WalrusClient({
            network: CONFIG.WALRUS.NETWORK,
            suiRpcUrl: CONFIG.RPC_URL,
        });

        // Get the active package ID from the system object
        const systemObject = await walrusClient.systemObject();
        const walrusPackageId = systemObject.package_id;

        // Create transaction to burn the blob
        const { Transaction } = await import('@mysten/sui/transactions');
        const tx = new Transaction();

        tx.setGasBudget(100_000_000); // 0.1 SUI

        // Call blob::burn which allows owner to destroy the blob at any time
        tx.moveCall({
            target: `${walrusPackageId}::blob::burn`,
            arguments: [
                tx.object(blobObjectId),
            ],
        });

        // Sign and execute the transaction
        tx.setSenderIfNotSet(account.address);

        const suiClient = new SuiClient({ url: CONFIG.RPC_URL });
        const bytes = await tx.build({ client: suiClient });

        const { signature } = await wallet.features['sui:signTransaction'].signTransaction({
            transaction: {
                toJSON: async () => {
                    return await tx.toJSON({ client: suiClient, supportedIntents: [] });
                }
            },
            account,
            chain: 'sui:mainnet',
        });

        const result = await suiClient.executeTransactionBlock({
            transactionBlock: bytes,
            signature,
            options: {
                showEffects: true,
            },
        });

        return {
            digest: result.digest,
        };

    } catch (error) {
        throw error;
    }
}
