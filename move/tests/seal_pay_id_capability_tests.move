#[test_only]
module seal_object_id_capability::seal_pay_id_capability_tests {
    use sui::test_scenario::{Self as ts};
    use sui::coin;
    use sui::sui::SUI;
    use seal_object_id_capability::seal_pay_id_capability::{Self, SealPayStation, PayStationTicket};
    use seal_object_id_capability::seal_object_id_capability;

    // Test addresses
    const BENEFICIARY: address = @0xB0B;
    const USER1: address = @0xCAFE;
    const USER2: address = @0xDEAD;
    
    const PRICE: u64 = 1_000_000_000; // 1 SUI

    #[test]
    /// Test creating a pay station
    fun test_create_pay_station() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // Verify the pay station was created with correct values
        ts::next_tx(&mut scenario, USER1);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            
            assert!(seal_pay_id_capability::get_amount(&station) == PRICE);
            assert!(seal_pay_id_capability::get_beneficiary(&station) == BENEFICIARY);
            assert!(seal_pay_id_capability::get_balance(&station) == 0);
            
            ts::return_shared(station);
        };
        
        // Verify ticket was sent to beneficiary
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            
            // Verify ticket points to the correct station
            assert!(seal_pay_id_capability::get_station_id(&ticket) == object::id(&station));
            
            ts::return_to_sender(&scenario, ticket);
            ts::return_shared(station);
        };
        
        ts::end(scenario);
    }

    #[test]
    /// Test paying for access and receiving capability
    fun test_pay_for_access() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays for access
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );
            
            // Verify balance increased
            assert!(seal_pay_id_capability::get_balance(&station) == PRICE);
            
            // Verify capability is for the correct station
            let seal_id = seal_object_id_capability::get_seal_id(&capability);
            let station_id_bytes = object::id_to_bytes(&object::id(&station));
            assert!(seal_id == station_id_bytes);
            
            // Clean up
            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment); // Burn the empty coin
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test multiple payments accumulate balance
    fun test_multiple_payments() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );
            
            assert!(seal_pay_id_capability::get_balance(&station) == PRICE);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // USER2 pays
        ts::next_tx(&mut scenario, USER2);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );
            
            // Balance should be 2x PRICE
            assert!(seal_pay_id_capability::get_balance(&station) == PRICE * 2);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test overpayment (paying more than required)
    fun test_overpayment() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays more than required (has overpayment in coin)
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let overpayment = PRICE + 500_000_000; // Mint 1.5 SUI
            let mut payment = coin::mint_for_testing<SUI>(overpayment, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            // Balance should only have exactly PRICE (not overpayment)
            assert!(seal_pay_id_capability::get_balance(&station) == PRICE);

            // Payment coin should still have the remainder
            assert!(coin::value(&payment) == 500_000_000);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::EInsufficientPayment)]
    /// Test that insufficient payment fails
    fun test_insufficient_payment_fails() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 tries to pay less than required
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let insufficient = PRICE - 1; // Mint 1 less than required
            let mut payment = coin::mint_for_testing<SUI>(insufficient, ts::ctx(&mut scenario));

            // Should abort with EInsufficientPayment
            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };
        
        ts::end(scenario);
    }

    #[test]
    /// Test beneficiary can withdraw funds
    fun test_withdraw() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // Beneficiary withdraws
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            
            let withdrawn = seal_pay_id_capability::withdraw(
                &mut station,
                ts::ctx(&mut scenario)
            );
            
            // Verify withdrawn amount
            assert!(coin::value(&withdrawn) == PRICE);
            
            // Verify balance is now zero
            assert!(seal_pay_id_capability::get_balance(&station) == 0);
            
            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that non-beneficiary cannot withdraw
    fun test_unauthorized_withdraw_fails() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // USER2 (not beneficiary) tries to withdraw
        ts::next_tx(&mut scenario, USER2);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            
            // Should abort with ENotBeneficiary
            let withdrawn = seal_pay_id_capability::withdraw(
                &mut station,
                ts::ctx(&mut scenario)
            );
            
            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };
        
        ts::end(scenario);
    }

    #[test]
    /// Test capability works with seal_approve
    fun test_capability_with_seal_approve() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays for access
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );
            
            // Get the seal_id (station's object ID)
            let seal_id = seal_object_id_capability::get_seal_id(&capability);
            
            // Verify seal_approve works with the capability
            seal_object_id_capability::seal_approve(
                seal_id,
                &capability,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test multiple capabilities for same station
    fun test_multiple_capabilities_same_station() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // USER1 pays using public function
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );
            
            // Transfer capability to USER1
            transfer::public_transfer(capability, USER1);

            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // Verify USER1 received the capability
        ts::next_tx(&mut scenario, USER1);
        {
            let capability = ts::take_from_sender<seal_object_id_capability::ObjectIdDecryptionCapability>(&scenario);
            
            // Verify it works
            let seal_id = seal_object_id_capability::get_seal_id(&capability);
            assert!(seal_id.length() == 32);
            
            ts::return_to_sender(&scenario, capability);
        };
        
        ts::end(scenario);
    }

    #[test]
    /// Test ticket creation and station ID retrieval
    fun test_ticket_station_link() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // Verify ticket was sent to beneficiary and points to station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            
            // Verify ticket points to the correct station
            let station_id = seal_pay_id_capability::get_station_id(&ticket);
            assert!(station_id == object::id(&station));
            
            ts::return_to_sender(&scenario, ticket);
            ts::return_shared(station);
        };
        
        ts::end(scenario);
    }

    #[test]
    /// Test multiple pay stations create multiple tickets
    fun test_multiple_tickets() {
        let mut scenario = ts::begin(BENEFICIARY);
        
        // Create first pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };
        
        // Create second pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE * 2,
                ts::ctx(&mut scenario)
            );
        };
        
        // Verify beneficiary received two tickets
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let ticket1 = ts::take_from_sender<PayStationTicket>(&scenario);
            let ticket2 = ts::take_from_sender<PayStationTicket>(&scenario);
            
            // Verify tickets point to different stations
            let station_id1 = seal_pay_id_capability::get_station_id(&ticket1);
            let station_id2 = seal_pay_id_capability::get_station_id(&ticket2);
            assert!(station_id1 != station_id2);
            
            ts::return_to_sender(&scenario, ticket1);
            ts::return_to_sender(&scenario, ticket2);
        };
        
        ts::end(scenario);
    }

    #[test]
    /// Test beneficiary granting free access to a recipient
    fun test_grant_access() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Beneficiary grants free access to USER1
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            seal_pay_id_capability::grant_access(
                &mut station,
                USER1,
                ts::ctx(&mut scenario)
            );

            // Verify balance is still zero (no payment was made)
            assert!(seal_pay_id_capability::get_balance(&station) == 0);

            ts::return_shared(station);
        };

        // Verify USER1 received the capability
        ts::next_tx(&mut scenario, USER1);
        {
            let capability = ts::take_from_sender<seal_object_id_capability::ObjectIdDecryptionCapability>(&scenario);
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            // Verify capability is for the correct station
            let seal_id = seal_object_id_capability::get_seal_id(&capability);
            let station_id_bytes = object::id_to_bytes(&object::id(&station));
            assert!(seal_id == station_id_bytes);

            // Clean up
            seal_object_id_capability::burn_capability(capability);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that non-beneficiary cannot grant access
    fun test_unauthorized_grant_access_fails() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // USER1 tries to grant access (should fail)
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            // This should abort with ENotBeneficiary
            seal_pay_id_capability::grant_access(
                &mut station,
                USER2,
                ts::ctx(&mut scenario)
            );

            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test that total_payments counter increments correctly
    fun test_total_payments_counter() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Verify counter starts at 0
        ts::next_tx(&mut scenario, USER1);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            assert!(seal_pay_id_capability::get_total_payments(&station) == 0);
            ts::return_shared(station);
        };

        // USER1 pays - counter should be 1
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            assert!(seal_pay_id_capability::get_total_payments(&station) == 1);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // USER2 pays - counter should be 2
        ts::next_tx(&mut scenario, USER2);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            assert!(seal_pay_id_capability::get_total_payments(&station) == 2);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test deleting a pay station with balance (requires ticket)
    fun test_delete_pay_station() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // USER1 pays
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // Beneficiary deletes station with ticket
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            seal_pay_id_capability::delete_pay_station(station, ticket, ts::ctx(&mut scenario));
        };

        // Verify beneficiary received the remaining balance as a coin
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let coin = ts::take_from_sender<coin::Coin<SUI>>(&scenario);
            assert!(coin::value(&coin) == PRICE);
            coin::burn_for_testing(coin);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test deleting a pay station with zero balance
    fun test_delete_empty_pay_station() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Beneficiary deletes station with no payments
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            seal_pay_id_capability::delete_pay_station(station, ticket, ts::ctx(&mut scenario));
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that non-beneficiary cannot delete a pay station
    fun test_unauthorized_delete_fails() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Transfer ticket to USER1 so they can attempt deletion
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            transfer::public_transfer(ticket, USER1);
        };

        // USER1 tries to delete (should fail - not beneficiary)
        ts::next_tx(&mut scenario, USER1);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            seal_pay_id_capability::delete_pay_station(station, ticket, ts::ctx(&mut scenario));
        };

        ts::end(scenario);
    }

    #[test]
    /// Test beneficiary can update the price
    fun test_update_price() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Beneficiary updates the price
        let new_price = PRICE * 2;
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            assert!(seal_pay_id_capability::get_amount(&station) == PRICE);

            seal_pay_id_capability::update_price(
                &mut station,
                new_price,
                ts::ctx(&mut scenario)
            );

            assert!(seal_pay_id_capability::get_amount(&station) == new_price);
            ts::return_shared(station);
        };

        // Verify USER1 must pay the new price
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(new_price, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            assert!(seal_pay_id_capability::get_balance(&station) == new_price);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that non-beneficiary cannot update the price
    fun test_unauthorized_update_price_fails() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // USER1 tries to update price (should fail)
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            seal_pay_id_capability::update_price(
                &mut station,
                PRICE * 2,
                ts::ctx(&mut scenario)
            );
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test transferring beneficiary rights to a new address
    fun test_update_beneficiary() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a pay station
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // USER1 pays (so there's balance)
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        // Beneficiary transfers ownership to USER2
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);

            seal_pay_id_capability::update_beneficiary(
                &mut station,
                ticket,
                USER2,
                ts::ctx(&mut scenario)
            );

            assert!(seal_pay_id_capability::get_beneficiary(&station) == USER2);
            ts::return_shared(station);
        };

        // USER2 (new beneficiary) can now withdraw
        ts::next_tx(&mut scenario, USER2);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            let withdrawn = seal_pay_id_capability::withdraw(
                &mut station,
                ts::ctx(&mut scenario)
            );

            assert!(coin::value(&withdrawn) == PRICE);
            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };

        // Verify USER2 received the ticket
        ts::next_tx(&mut scenario, USER2);
        {
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            ts::return_to_sender(&scenario, ticket);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that non-beneficiary cannot transfer ownership
    fun test_unauthorized_update_beneficiary_fails() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Transfer ticket to USER1
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            transfer::public_transfer(ticket, USER1);
        };

        // USER1 tries to update beneficiary (should fail - not beneficiary)
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);

            seal_pay_id_capability::update_beneficiary(
                &mut station,
                ticket,
                USER1,
                ts::ctx(&mut scenario)
            );

            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    // ==================== Edge Case Tests ====================

    #[test]
    /// Test creating and paying a zero-price station
    fun test_zero_price_station() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create a station with price = 0
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                0,
                ts::ctx(&mut scenario)
            );
        };

        // Verify price is 0
        ts::next_tx(&mut scenario, USER1);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            assert!(seal_pay_id_capability::get_amount(&station) == 0);
            ts::return_shared(station);
        };

        // USER1 "pays" 0 and gets a capability
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(0, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            // Balance should still be 0
            assert!(seal_pay_id_capability::get_balance(&station) == 0);
            // Counter should still increment
            assert!(seal_pay_id_capability::get_total_payments(&station) == 1);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test withdrawing when balance is zero returns a zero-value coin
    fun test_withdraw_zero_balance() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Withdraw with no payments made
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            let withdrawn = seal_pay_id_capability::withdraw(
                &mut station,
                ts::ctx(&mut scenario)
            );

            assert!(coin::value(&withdrawn) == 0);
            assert!(seal_pay_id_capability::get_balance(&station) == 0);

            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that old beneficiary is locked out after ownership transfer
    fun test_old_beneficiary_locked_out_after_transfer() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Transfer ownership to USER2
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);

            seal_pay_id_capability::update_beneficiary(
                &mut station,
                ticket,
                USER2,
                ts::ctx(&mut scenario)
            );

            ts::return_shared(station);
        };

        // Old beneficiary tries to withdraw — should fail
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            let withdrawn = seal_pay_id_capability::withdraw(
                &mut station,
                ts::ctx(&mut scenario)
            );

            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ENotBeneficiary)]
    /// Test that old beneficiary cannot grant access after transfer
    fun test_old_beneficiary_cannot_grant_after_transfer() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Transfer ownership to USER2
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);

            seal_pay_id_capability::update_beneficiary(
                &mut station,
                ticket,
                USER2,
                ts::ctx(&mut scenario)
            );

            ts::return_shared(station);
        };

        // Old beneficiary tries to grant access — should fail
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            seal_pay_id_capability::grant_access(
                &mut station,
                USER1,
                ts::ctx(&mut scenario)
            );

            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::EInsufficientPayment)]
    /// Test that old price is insufficient after price increase
    fun test_insufficient_payment_after_price_increase() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Beneficiary doubles the price
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            seal_pay_id_capability::update_price(
                &mut station,
                PRICE * 2,
                ts::ctx(&mut scenario)
            );
            ts::return_shared(station);
        };

        // USER1 tries to pay the old price — should fail
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station,
                &mut payment,
                ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test that grant_access does not increment the payment counter
    fun test_grant_access_does_not_increment_counter() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Grant free access to USER1 and USER2
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            seal_pay_id_capability::grant_access(&mut station, USER1, ts::ctx(&mut scenario));
            seal_pay_id_capability::grant_access(&mut station, USER2, ts::ctx(&mut scenario));

            // Counter should still be 0 — grants are not payments
            assert!(seal_pay_id_capability::get_total_payments(&station) == 0);
            assert!(seal_pay_id_capability::get_balance(&station) == 0);

            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test multiple withdraw cycles (pay, withdraw, pay again, withdraw again)
    fun test_multiple_withdraw_cycles() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Cycle 1: USER1 pays, beneficiary withdraws
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station, &mut payment, ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let withdrawn = seal_pay_id_capability::withdraw(&mut station, ts::ctx(&mut scenario));
            assert!(coin::value(&withdrawn) == PRICE);
            assert!(seal_pay_id_capability::get_balance(&station) == 0);
            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };

        // Cycle 2: USER2 pays, beneficiary withdraws again
        ts::next_tx(&mut scenario, USER2);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station, &mut payment, ts::ctx(&mut scenario)
            );

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let withdrawn = seal_pay_id_capability::withdraw(&mut station, ts::ctx(&mut scenario));
            assert!(coin::value(&withdrawn) == PRICE);
            assert!(seal_pay_id_capability::get_balance(&station) == 0);
            // Total payments should be 2 across both cycles
            assert!(seal_pay_id_capability::get_total_payments(&station) == 2);
            coin::burn_for_testing(withdrawn);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ETicketMismatch)]
    /// Test that wrong ticket cannot be used for update_beneficiary
    fun test_wrong_ticket_update_beneficiary_fails() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create two stations
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY, PRICE, ts::ctx(&mut scenario)
            );
        };

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY, PRICE * 2, ts::ctx(&mut scenario)
            );
        };

        // Try to update beneficiary of one station using the other's ticket
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let ticket1 = ts::take_from_sender<PayStationTicket>(&scenario);
            let ticket2 = ts::take_from_sender<PayStationTicket>(&scenario);
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            let station_id = object::id(&station);
            let (matching, wrong) = if (seal_pay_id_capability::get_station_id(&ticket1) == station_id) {
                (ticket1, ticket2)
            } else {
                (ticket2, ticket1)
            };

            ts::return_to_sender(&scenario, matching);

            // Should fail with ETicketMismatch
            seal_pay_id_capability::update_beneficiary(
                &mut station, wrong, USER1, ts::ctx(&mut scenario)
            );

            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test updating price to zero makes the station free
    fun test_update_price_to_zero() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Lower price to 0
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            seal_pay_id_capability::update_price(&mut station, 0, ts::ctx(&mut scenario));
            assert!(seal_pay_id_capability::get_amount(&station) == 0);
            ts::return_shared(station);
        };

        // USER1 pays 0 and gets a capability
        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(0, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station, &mut payment, ts::ctx(&mut scenario)
            );

            assert!(seal_pay_id_capability::get_balance(&station) == 0);
            assert!(seal_pay_id_capability::get_total_payments(&station) == 1);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test that beneficiary can be set to a different address than the creator
    fun test_beneficiary_different_from_creator() {
        let mut scenario = ts::begin(USER1);

        // USER1 creates a station with USER2 as beneficiary
        ts::next_tx(&mut scenario, USER1);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                USER2,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        // Verify USER2 is beneficiary (not USER1)
        ts::next_tx(&mut scenario, USER2);
        {
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            assert!(seal_pay_id_capability::get_beneficiary(&station) == USER2);
            ts::return_shared(station);

            // USER2 should have the ticket
            let ticket = ts::take_from_sender<PayStationTicket>(&scenario);
            ts::return_to_sender(&scenario, ticket);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test paying with exact amount leaves zero remainder in coin
    fun test_exact_payment_zero_remainder() {
        let mut scenario = ts::begin(BENEFICIARY);

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        ts::next_tx(&mut scenario, USER1);
        {
            let mut station = ts::take_shared<SealPayStation<SUI>>(&scenario);
            let mut payment = coin::mint_for_testing<SUI>(PRICE, ts::ctx(&mut scenario));

            let capability = seal_pay_id_capability::pay_for_access(
                &mut station, &mut payment, ts::ctx(&mut scenario)
            );

            // Remainder should be exactly 0
            assert!(coin::value(&payment) == 0);

            seal_object_id_capability::burn_capability(capability);
            coin::burn_for_testing(payment);
            ts::return_shared(station);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = seal_pay_id_capability::ETicketMismatch)]
    /// Test that wrong ticket cannot be used to delete a station
    fun test_wrong_ticket_delete_fails() {
        let mut scenario = ts::begin(BENEFICIARY);

        // Create two pay stations
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE,
                ts::ctx(&mut scenario)
            );
        };

        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            seal_pay_id_capability::create_pay_station<SUI>(
                BENEFICIARY,
                PRICE * 2,
                ts::ctx(&mut scenario)
            );
        };

        // Try to delete first station with second station's ticket
        ts::next_tx(&mut scenario, BENEFICIARY);
        {
            // Take both tickets - the second one taken will be from the first station created
            let ticket1 = ts::take_from_sender<PayStationTicket>(&scenario);
            let ticket2 = ts::take_from_sender<PayStationTicket>(&scenario);

            // Take a station - we'll try to use the wrong ticket
            let station = ts::take_shared<SealPayStation<SUI>>(&scenario);

            // Use whichever ticket doesn't match
            let station_id = object::id(&station);
            let (matching, wrong) = if (seal_pay_id_capability::get_station_id(&ticket1) == station_id) {
                (ticket1, ticket2)
            } else {
                (ticket2, ticket1)
            };

            // Return the matching ticket, use the wrong one
            ts::return_to_sender(&scenario, matching);

            // Should fail with ETicketMismatch
            seal_pay_id_capability::delete_pay_station(station, wrong, ts::ctx(&mut scenario));
        };

        ts::end(scenario);
    }
}

