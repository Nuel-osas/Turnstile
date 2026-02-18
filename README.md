# Turnstile

A decentralized pay-to-access file sharing app built on [Sui](https://docs.sui.io/), [Seal](https://seal-docs.wal.app/), and [Walrus](https://docs.wal.app/). Creators set up channels with a subscription price, share encrypted files, and subscribers pay in SUI to access them.

**Live app**: [turnstile.wal.app](https://turnstile.wal.app/) — hosted as a Walrus Site on mainnet.

**Try it**: [Access an example file](https://turnstile.wal.app/?access=0x38c1217a67d340874844a6d8bddfbf19524cd9f678561cc5d5a1c76a912c6208) — subscribe to a channel with a tiny SUI payment, then decrypt and download the file.

## Features

- **Channels**: Create pay-gated channels with a subscription price in SUI
- **Share**: Encrypt files and share them to Walrus or as downloadable packages
- **Subscribe & Access**: Pay to subscribe, then decrypt and download files
- **Walrus Storage**: Encrypted files are stored on decentralized Walrus storage
- **Shareable Links**: Copy a link to any file for easy sharing with subscribers
- **Hybrid Encryption**: AES-256-GCM for file data, Seal identity-based encryption for keys
- **Session Keys**: 10-minute wallet authorization for seamless decryption

## Quick Start

### Prerequisites

- Sui wallet browser extension (Sui Wallet, Suiet, or Ethos)
- SUI tokens for gas and subscriptions (mainnet)
- Node.js 18+ and npm

### Install & Run

```bash
npm install
npm run dev
```

Open http://localhost:5173 in your browser.

### Build for Production

```bash
npm run build
```

The single-file output will be in `dist/index.html`. Deploy to Walrus Sites or any static web host.

## Usage

### Share (Creator)

1. **Connect Wallet** and switch to the **Share** tab
2. **Create a Channel**: Set a subscription price in SUI
3. **Share Files**: Select a channel, pick a file, and either:
   - **Share to Walrus** — encrypts and uploads to decentralized storage, gives you a shareable link
   - **Share & Download** — encrypts and downloads a `.json` package to share manually
4. **Manage**: View channel files, copy shareable links, withdraw earnings, or delete channels

### Access (Subscriber)

1. **Connect Wallet** and open a shared link, or switch to the **Access** tab
2. **Subscribe** when prompted — pay the channel's price in SUI
3. **Access & Download** — the file is decrypted and downloaded automatically
4. **Manage Subscriptions** — view and manage your active subscriptions

Files can also be accessed manually by entering a Walrus File ID or opening a local `.json` package.

## Architecture

### Move Contracts

Located in `/move/sources/`:

- **seal_object_id_capability.move**: Core capability system — creates decryption capabilities tied to object IDs, with `seal_approve` for Seal verification
- **seal_pay_id_capability.move**: Payment-gated access — channels with price and beneficiary, subscription returns a decryption capability, beneficiary can withdraw accumulated funds

### Frontend Structure

```
src/
├── config/
│   └── constants.js          # Configuration and contract addresses
├── services/
│   ├── file-crypto.js        # AES-256-GCM encryption/decryption
│   ├── seal-encryption.js    # Seal SDK integration + session keys
│   ├── pay-station.js        # Channel CRUD + subscription operations
│   ├── walrus-upload.js      # Upload encrypted files to Walrus
│   └── walrus-download.js    # Download and query encrypted files
├── utils/
│   ├── wallet.js             # Wallet connection management
│   ├── notifications.js      # User notifications
│   └── file-utils.js         # File handling utilities
├── styles/
│   └── main.css
└── main.js                   # Application entry point + URL routing
```

### Encryption Flow

1. **Creator** encrypts a file with a random AES-256 key, then encrypts the AES key with Seal using the channel ID. The encrypted package is uploaded to Walrus or downloaded locally.

2. **Subscriber** pays the channel's subscription price, receiving a decryption capability. Seal uses this capability to decrypt the AES key, which decrypts the file.

### Deploying Move Contracts

The repository includes a pre-configured mainnet deployment. To deploy your own:

```bash
cd move
sui move build
sui client publish --gas-budget 100000000
```

Update `src/config/constants.js` with your package ID.

## Security

- Symmetric keys never leave the browser unencrypted
- Channel ID = Seal ID (subscription proves access)
- Subscriptions are transferable on-chain
- No admin control — fully decentralized
- Session keys are time-limited

## Resources

- [Seal Documentation](https://seal-docs.wal.app/)
- [Walrus Documentation](https://docs.wal.app/)
- [Sui Documentation](https://docs.sui.io/)

## License

MIT

## Support

- [Open an issue on GitHub](https://github.com/gdanezis/Turnstile/issues)
- [Sui Discord #seal channel](https://discord.com/channels/916379725201563759/1356767654265880586)
