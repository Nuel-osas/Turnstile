# Contributing to Seal Pay-to-Read Demo

Thank you for your interest in contributing! This project serves as an educational example of Seal SDK integration with Sui blockchain.

## Development Setup

### Prerequisites

1. **Sui CLI**: Install from [Sui documentation](https://docs.sui.io/guides/developer/getting-started/sui-install)
   ```bash
   cargo install --locked --git https://github.com/MystenLabs/sui.git --branch mainnet sui
   ```

2. **Node.js**: Version 18 or later ([download](https://nodejs.org/))

3. **Sui Wallet**: Browser extension for testing
   - [Sui Wallet](https://chromewebstore.google.com/detail/sui-wallet)
   - [Suiet](https://suiet.app/)
   - [Ethos](https://ethoswallet.xyz/)

4. **SUI Tokens**: For testing (testnet or mainnet)

### Installation

1. **Fork the repository** on GitHub

2. **Clone your fork**:
   ```bash
   git clone https://github.com/YOUR-USERNAME/seal-demo.git
   cd seal-demo
   ```

3. **Install dependencies**:
   ```bash
   npm install
   ```

4. **Build Move contracts**:
   ```bash
   cd move
   sui move build
   sui move test
   ```

5. **Start development server**:
   ```bash
   npm run dev
   ```

6. Open http://localhost:5173 in your browser

## Development Workflow

### Branch Strategy

- `main`: Stable, production-ready code
- `develop`: Integration branch for features
- `feature/your-feature-name`: Your feature branches

### Making Changes

1. **Create a feature branch**:
   ```bash
   git checkout -b feature/your-feature-name
   ```

2. **Make your changes** following our code style guidelines

3. **Test your changes**:
   ```bash
   # Test Move contracts
   cd move && sui move test

   # Manual UI testing required (no automated tests yet)
   npm run dev
   ```

4. **Commit your changes**:
   ```bash
   git add .
   git commit -m "feat: brief description of your changes"
   ```

5. **Push to your fork**:
   ```bash
   git push origin feature/your-feature-name
   ```

6. **Open a Pull Request** on GitHub

## Code Style Guidelines

### JavaScript/Node.js

- **Comments**: Use JSDoc comments for all exported functions
  ```javascript
  /**
   * Encrypt file data with AES-256-GCM
   * @param {ArrayBuffer} fileData - File data to encrypt
   * @param {CryptoKey} key - AES key
   * @returns {Promise<{encryptedData: Uint8Array, iv: Uint8Array}>}
   */
  export async function encryptFile(fileData, key) {
      // Implementation
  }
  ```

- **Naming**: Use camelCase for variables and functions
- **Educational Focus**: Prioritize clarity over cleverness
- **Error Handling**: Always provide user-friendly error messages
- **Async/Await**: Prefer async/await over raw promises

### Move Contracts

- **Comments**: Document all public functions with Move doc comments
  ```move
  /// Create a new SealPayStation
  ///
  /// Anyone can create a pay station to monetize access to their content.
  /// A PayStationTicket is sent to the beneficiary for easy discovery.
  public fun create_pay_station<COINTYPE>(...)
  ```

- **Testing**: Add test cases for new functionality
- **Events**: Emit events for state changes
- **Type Safety**: Use appropriate generics and type constraints

### General Principles

1. **Keep it Educational**: This is a teaching tool, not a production framework
2. **One Concept Per PR**: Focus pull requests on single features/fixes
3. **Document Decisions**: Explain "why" in comments, not just "what"
4. **Security-Conscious**: Consider security implications of changes
5. **No External Crypto**: Use only Web Crypto API and Seal SDK

## Commit Message Format

Follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <description>

[optional body]

[optional footer]
```

**Types**:
- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation changes
- `style`: Code style changes (formatting)
- `refactor`: Code refactoring
- `test`: Adding tests
- `chore`: Maintenance tasks

**Examples**:
```
feat(encryption): add metadata encryption support
fix(wallet): handle disconnection edge case
docs(readme): update installation instructions
test(contracts): add pay station withdrawal tests
```

## Pull Request Process

### Before Submitting

- [ ] Code follows style guidelines
- [ ] Move tests pass (`cd move && sui move test`)
- [ ] Manual UI testing completed
- [ ] Documentation updated (README, JSDoc, Move comments)
- [ ] CHANGELOG.md updated (if applicable)
- [ ] No console.log statements in final code
- [ ] Security implications considered

### PR Description Template

```markdown
## Description
Brief description of changes

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Documentation update
- [ ] Refactoring
- [ ] Test improvement

## Testing
How did you test these changes?

## Checklist
- [ ] Code follows project style
- [ ] Tests pass
- [ ] Documentation updated
- [ ] CHANGELOG.md updated
```

### Review Process

1. Maintainer will review within 1 week
2. Address feedback with new commits
3. Once approved, maintainer will merge
4. PR will be squashed into a single commit

## Testing Guidelines

### Move Contracts

- Add tests in `/move/tests/`
- Test both success and failure cases
- Use descriptive test names
- Run: `cd move && sui move test`

Example:
```move
#[test]
fun test_pay_station_creation() {
    // Test setup
    // Test execution
    // Assertions
}
```

### Frontend

Currently manual testing only. Helpful to test:

1. **Wallet Connection**: Multiple wallet types
2. **Station Creation**: Various price points
3. **File Encryption**: Different file types/sizes
4. **Payment Flow**: From different accounts
5. **Decryption**: With and without capabilities
6. **Error Cases**: Invalid inputs, insufficient gas

## Documentation

### When to Update Docs

- New features: Update README.md
- Config changes: Update README.md and comments in constants.js
- Security implications: Update SECURITY.md
- Breaking changes: Update CHANGELOG.md and README.md

### Documentation Style

- Use clear, simple language
- Include code examples
- Add links to relevant resources
- Keep line length under 120 characters

## Areas for Contribution

We welcome contributions in these areas:

### High Priority

- [ ] Metadata encryption implementation
- [ ] Package integrity verification (HMAC)
- [ ] Frontend unit tests (Vitest/Jest)
- [ ] TypeScript migration
- [ ] Example workflows with screenshots

### Medium Priority

- [ ] Automated UI testing
- [ ] Multi-coin support (not just SUI)
- [ ] Bulk file operations
- [ ] Station marketplace UI
- [ ] Performance benchmarks

### Low Priority

- [ ] Internationalization (i18n)
- [ ] Dark mode theme
- [ ] Mobile responsive improvements
- [ ] Accessibility enhancements
- [ ] Docker development environment

## Getting Help

- **Questions**: Open a GitHub Discussion
- **Bugs**: Open a GitHub Issue
- **Security**: See [SECURITY.md](SECURITY.md)
- **Sui/Seal**: Join [Sui Discord #seal channel](https://discord.com/channels/916379725201563759/1356767654265880586)

## Code of Conduct

This project follows the [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md). Please read and follow it in all interactions.

## Recognition

Contributors will be:
- Listed in CHANGELOG.md for their contributions
- Credited in release notes
- Added to a CONTRIBUTORS.md file (coming soon)

## License

By contributing, you agree that your contributions will be licensed under the MIT License (see [LICENSE](LICENSE)).

---

Thank you for helping make this educational resource better for everyone! 🎉
