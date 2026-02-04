/**
 * Configuration constants for the Seal Pay-to-Read demo
 * 
 * IMPORTANT: Update PACKAGE_ID and SEAL_KEY_SERVERS after deployment
 */

export const CONFIG = {
    NETWORK: 'mainnet',
    
    // Your deployed seal_object_id_capability package
    PACKAGE_ID: '0x83036adcd9010ad52655fd2b9ca9889a90a00eb937427e8d396c4cc5868d0e3f',
    
    // Seal key server configuration
    // Using 2 key servers with 2-of-2 threshold for enhanced security
    // Both servers must respond - no single point of compromise
    SEAL_KEY_SERVERS: [
        {
            objectId: '0xe0eb52eba9261b96e895bbb4deca10dcd64fbc626a1133017adcd5131353fd10',
            url: 'https://open.key-server.mainnet.seal.mirai.cloud',
            weight: 1,
        },
        {
            objectId: '0x145540d931f182fef76467dd8074c9839aea126852d90d18e1556fcbbd1208b6',
            url: 'https://seal-mainnet-open.overclock.run',
            weight: 1,
        }
    ],
    
    // Threshold for Seal encryption (how many key servers needed)
    SEAL_THRESHOLD: 1, // 1-of-2 threshold - only one server needed for availability, two for redundancy
    
    // RPC endpoint for Sui mainnet
    RPC_URL: 'https://fullnode.mainnet.sui.io:443',
    
    // Session key configuration
    SESSION_KEY_TTL_MIN: 10, // 10 minutes - user must re-sign after expiry
    SESSION_KEY_STORAGE: 'localStorage', // Use localStorage for session persistence
    
    // File size limit (10MB)
    MAX_FILE_SIZE: 10 * 1024 * 1024,

    // Walrus storage configuration
    WALRUS: {
        NETWORK: 'mainnet',
        AGGREGATOR: 'https://aggregator.walrus-mainnet.walrus.space',
        UPLOAD_RELAY: 'https://upload-relay.mainnet.walrus.space',
        EPOCHS: 50, // Fixed storage duration (~2 years, each epoch is ~2 weeks on mainnet)
        BLOB_TYPE: '0xfdc88f7d7cf30afab2f82e8380d11ee8f70efb90e863d1de8616fae1bb09ea77::blob::Blob',
        // Custom attributes for identifying seal-encrypted blobs
        CONTENT_TYPE_ATTRIBUTE: 'content-type',
        ENCRYPTED_ATTRIBUTE: 'x-seal-encrypted',
        PAY_STATION_ATTRIBUTE: 'x-seal-pay-station',
        VERSION_ATTRIBUTE: 'x-seal-version',
    },
};

// Module names for contract calls
export const MODULES = {
    SEAL_OBJECT_ID_CAPABILITY: 'seal_object_id_capability',
    SEAL_PAY_ID_CAPABILITY: 'seal_pay_id_capability',
};

// Object type names for queries
export const TYPES = {
    PAY_STATION: (packageId) => `${packageId}::seal_pay_id_capability::SealPayStation<0x2::sui::SUI>`,
    PAY_STATION_TICKET: (packageId) => `${packageId}::seal_pay_id_capability::PayStationTicket`,
    CAPABILITY: (packageId) => `${packageId}::seal_object_id_capability::ObjectIdDecryptionCapability`,
};
