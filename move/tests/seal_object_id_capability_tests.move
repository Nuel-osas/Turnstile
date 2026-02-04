#[test_only]
module seal_object_id_capability::seal_object_id_capability_tests {
    use seal_object_id_capability::seal_object_id_capability::{Self, ObjectIdDecryptionCapability};
    use sui::test_scenario::{Self as ts};

    // Test addresses
    const USER1: address = @0xB0B;
    const USER2: address = @0xCAFE;

    #[test]
    /// Test creating capability and using it for seal_approve
    fun test_create_and_approve_capability() {
        let mut scenario = ts::begin(USER1);

        // Create a test object to associate the capability with
        let mut test_object_uid = object::new(ts::ctx(&mut scenario));
        
        // USER1 creates a capability for the test object
        let cap = seal_object_id_capability::create_capability(
            &mut test_object_uid,
            ts::ctx(&mut scenario)
        );
        
        let seal_id = seal_object_id_capability::get_seal_id(&cap);

        // USER1 can approve with the capability
        seal_object_id_capability::seal_approve(
            seal_id,
            &cap,
            ts::ctx(&mut scenario)
        );
        
        // Burn the capability
        seal_object_id_capability::burn_capability(cap);
        
        // Clean up test object
        object::delete(test_object_uid);

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_object_id_capability::EInvalidSealId)]
    /// Test that wrong seal_id cannot be used
    fun test_wrong_seal_id_fails() {
        let mut scenario = ts::begin(USER1);

        // Create a test object
        let mut test_object_uid = object::new(ts::ctx(&mut scenario));
        
        // USER1 creates a capability
        let cap = seal_object_id_capability::create_capability(
            &mut test_object_uid,
            ts::ctx(&mut scenario)
        );
        
        let wrong_seal_id = vector[1, 2, 3, 4];

        // Should abort with EInvalidSealId
        seal_object_id_capability::seal_approve(
            wrong_seal_id,
            &cap,
            ts::ctx(&mut scenario)
        );
        
        seal_object_id_capability::burn_capability(cap);
        object::delete(test_object_uid);
        ts::end(scenario);
    }

    #[test]
    /// Test capability transfer
    fun test_transfer_capability() {
        let mut scenario = ts::begin(USER1);

        // Create a test object in first transaction
        ts::next_tx(&mut scenario, USER1);
        {
            let mut test_object_uid = object::new(ts::ctx(&mut scenario));
            
            // USER1 creates a capability
            let cap = seal_object_id_capability::create_capability(
                &mut test_object_uid,
                ts::ctx(&mut scenario)
            );
            transfer::public_transfer(cap, USER2);
            object::delete(test_object_uid);
        };

        // USER2 now owns it and can use it
        ts::next_tx(&mut scenario, USER2);
        {
            let cap = ts::take_from_sender<ObjectIdDecryptionCapability>(&scenario);
            let seal_id = seal_object_id_capability::get_seal_id(&cap);
            
            seal_object_id_capability::seal_approve(
                seal_id,
                &cap,
                ts::ctx(&mut scenario)
            );
            
            ts::return_to_sender(&scenario, cap);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test view functions
    fun test_view_functions() {
        let mut scenario = ts::begin(USER1);

        // Create a test object
        let mut test_object_uid = object::new(ts::ctx(&mut scenario));
        
        // Create capability
        let cap = seal_object_id_capability::create_capability(
            &mut test_object_uid,
            ts::ctx(&mut scenario)
        );
        
        // Check properties
        let seal_id = seal_object_id_capability::get_seal_id(&cap);
        assert!(seal_id.length() == 32); // Object ID is 32 bytes
        
        seal_object_id_capability::burn_capability(cap);
        object::delete(test_object_uid);
        ts::end(scenario);
    }

}
