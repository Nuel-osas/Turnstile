/// # Seal Capability Demo - Object-Based Access Control
/// 
/// This module demonstrates object-based access control for Seal's
/// decentralized key management system. Capabilities are tied to specific
/// Sui objects, allowing fine-grained access control.
/// 
/// ## Key Concepts
/// 
/// **Object Association**: Each capability is created for a specific object (identified by its UID).
/// The object's ID (as bytes) becomes the seal_id used for encryption/decryption.
/// 
/// **Ownership-Based Access**: The owner of the ObjectIdDecryptionCapability can decrypt
/// content associated with the object. Capabilities can be transferred, shared, or burned.
/// 
/// **No Admin Required**: Anyone can create capabilities for objects they have mutable
/// access to. Access control is purely through capability ownership.
/// 
/// ## Flow
/// 
/// 1. **Create Capability**: Create an ObjectIdDecryptionCapability for a specific object
/// 2. **Encryption**: Use the object's ID (stored in cap.for_id) as seal_id to encrypt with Seal
/// 3. **Decryption**: Capability owner calls seal_approve to authorize decryption
/// 4. **Cleanup**: Burn the capability when no longer needed
/// 
/// ## Security Properties
/// 
/// - Only capability owner can decrypt (verified by capability ownership)
/// - Capability is bound to a specific object (via for_id field)
/// - Capabilities can be transferred or shared like any Sui object
/// - No centralized admin or revocation mechanism
module seal_object_id_capability::seal_object_id_capability {
    use sui::event;

    // ==================== Error Codes ====================

    /// seal_id in transaction doesn't match capability's for_id (the associated object's ID)
    const EInvalidSealId: u64 = 0;

    // ==================== Objects ====================

    /// ObjectIdDecryptionCapability - Grants permission to decrypt content associated with a specific object
    /// 
    /// The `for_id` field stores the object ID (as bytes) that this capability grants access to.
    /// This `for_id` IS the seal_id used for encryption/decryption.
    /// Ownership of this capability grants decryption permission for the associated object.
    /// 
    /// **Important**: When encrypting content:
    /// 1. First create an ObjectIdDecryptionCapability for your object
    /// 2. Use `cap.for_id` (or call `get_seal_id(&cap)`) as the seal_id for Seal encryption
    /// 3. The capability owner can then decrypt by calling seal_approve
    public struct ObjectIdDecryptionCapability has key, store {
        id: UID,
        for_id: vector<u8>,  // Object ID bytes - this is the seal_id
    }

    // ==================== Events ====================

    /// Emitted when a new capability is created
    /// `for_id` is the object ID (as bytes) that the capability grants access to
    public struct CapabilityCreated has copy, drop {
        for_id: vector<u8>,  // The object ID this capability is associated with
    }

    /// Emitted when a capability is burned
    /// `for_id` is the object ID (as bytes) that the capability was associated with
    public struct CapabilityBurned has copy, drop {
        for_id: vector<u8>,  // The object ID this capability was associated with
    }

    // ==================== Public Functions ====================

    /// Create a new ObjectIdDecryptionCapability for a specific object
    /// 
    /// Creates a capability that grants decryption permission for content associated
    /// with the specified object. The object's ID (as bytes) becomes the seal_id.
    /// 
    /// **Parameters**:
    /// - `for_id`: Mutable reference to the UID of the object to associate with this capability
    /// - `ctx`: Transaction context
    /// 
    /// **Returns**: The new ObjectIdDecryptionCapability
    /// 
    /// **Usage**:
    /// ```
    /// // Assuming you have an object with a UID field
    /// let cap = create_capability(&mut my_object.id, ctx);
    /// let seal_id = get_seal_id(&cap); // Use this for Seal encryption
    /// transfer::public_transfer(cap, recipient);
    /// ```
    /// 
    /// **Emits**: CapabilityCreated event with the object's ID
    public fun create_capability(
        for_id: &mut UID,
        ctx: &mut TxContext
    ): ObjectIdDecryptionCapability {
        let cap_id = object::new(ctx);
        
        let capability = ObjectIdDecryptionCapability {
            id: cap_id,
            for_id: object::id_to_bytes(&object::uid_to_inner(for_id)),
        };
        
        // Emit event for tracking
        event::emit(CapabilityCreated {
            for_id: capability.for_id
        });
        
        capability
    }

    /// Burn (destroy) an ObjectIdDecryptionCapability
    /// 
    /// The owner can permanently destroy the capability when it's no longer needed.
    /// After burning, content associated with the object can never be decrypted again
    /// (unless a backup key was saved during encryption or another capability exists).
    /// 
    /// **Parameters**:
    /// - `cap`: The capability to burn (caller must own it)
    /// 
    /// **Emits**: CapabilityBurned event with the associated object's ID
    public fun burn_capability(cap: ObjectIdDecryptionCapability) {
        // Emit event before destroying
        event::emit(CapabilityBurned {
            for_id: cap.for_id,
        });
        
        // Destroy the capability
        let ObjectIdDecryptionCapability { id, for_id: _ } = cap;
        object::delete(id);
    }

    // ==================== Seal Integration ====================

    /// Verify capability for Seal decryption (called by Seal key servers)
    /// 
    /// **CRITICAL FUNCTION**: This is called by Seal's key servers before they
    /// cooperatively decrypt the symmetric key. If this function succeeds,
    /// decryption proceeds. If it aborts, decryption is denied.
    /// 
    /// **How Seal Uses This**:
    /// 1. User builds a transaction calling this function with their capability
    /// 2. User passes transaction bytes to Seal SDK's decrypt() method
    /// 3. Each key server executes the transaction in a "dry run" to verify authorization
    /// 4. If verification passes, key servers cooperatively decrypt
    /// 5. User receives decrypted symmetric key and can decrypt the content
    /// 
    /// **Verification**:
    /// - id must match the capability's for_id (the associated object's ID as bytes)
    /// - Ownership is verified by the fact that the capability must be passed as an argument
    /// 
    /// **Parameters**:
    /// - `id`: The identity being decrypted (must match cap.for_id)
    /// - `cap`: Reference to the user's ObjectIdDecryptionCapability (proves ownership)
    /// - `ctx`: Transaction context (sender verification)
    /// 
    /// **Note**: This function only reads the capability, doesn't modify it.
    /// The same capability can be used multiple times for repeated decryption.
    /// This function must be side-effect free and cannot emit events or modify state.
    entry fun seal_approve(
        id: vector<u8>,
        cap: &ObjectIdDecryptionCapability,
        ctx: &TxContext
    ) {
        // Verify id matches capability's for_id (the associated object's ID as bytes)
        assert!(id == cap.for_id, EInvalidSealId);
        
        // Ownership verification: The capability must be owned by the transaction sender
        // This is implicitly verified by Move's object ownership model since the
        // caller must have access to pass the capability reference
        // ctx.sender() can be used for additional checks if needed
        let _ = ctx; // Suppress unused variable warning
        
        // Return success (Seal key servers will proceed with decryption)
    }

    // ==================== View Functions ====================

    /// Get the seal_id from an ObjectIdDecryptionCapability
    /// 
    /// Returns the object ID (as bytes) that this capability grants access to.
    /// This is the seal_id that should be used for Seal encryption/decryption.
    /// 
    /// **Parameters**:
    /// - `cap`: Reference to the capability
    /// 
    /// **Returns**: The associated object's ID as bytes (the seal_id)
    public fun get_seal_id(cap: &ObjectIdDecryptionCapability): vector<u8> {
        let for_id_bytes = &cap.for_id;
        *for_id_bytes
    }
}
