/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { hilog } from '@kit.PerformanceAnalysisKit';
import { describe, beforeAll, it, afterEach, expect } from '@ohos/hypium';
import {
  Cart,
  CartLine,
  CartSnapshot,
  Coupon,
  CouponBook,
  Money,
  Order,
  OrderCenter,
  OrderCounts,
  OrderState,
  UserAccount
} from '../Shared/ShopModel';
import { defaultCouponBook } from '../Shared/TestData';
import { throwsSync } from '../Shared/AsyncSupport';
import { yieldToEventLoop } from '../Shared/TestDriver';

const DOMAIN: number = 0x0000;
const TAG: string = 'OrangeShoppingTest';

export default function operationReplayContractTest() {
  describe('OrangeShoppingOperationReplayContract', () => {
    beforeAll(() => {
      hilog.info(DOMAIN, TAG, '%{public}s', 'operation replay contract suite prepared');
    });

    afterEach(async () => {
      await yieldToEventLoop();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0010
     * @tc.name      operation_replay_cart_repeated_set_quantity_same_value_is_idempotent_001
     * @tc.desc      Verify setting the same quantity repeatedly leaves the cart unchanged.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_repeated_set_quantity_same_value_is_idempotent_001', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_repeated_set_quantity_same_value_is_idempotent_001');
      let cart: Cart = new Cart();
      expect(cart.add(1, 1000, 3)).assertEqual(3);
      expect(cart.setQuantity(1, 3)).assertEqual(3);
      expect(cart.setQuantity(1, 3)).assertEqual(3);
      expect(cart.quantityOf(1)).assertEqual(3);
      expect(cart.totalQuantity()).assertEqual(3);
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(3000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0020
     * @tc.name      operation_replay_cart_add_non_positive_quantity_leaves_state_unchanged_002
     * @tc.desc      Verify zero and negative add requests are no-ops on an existing cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_add_non_positive_quantity_leaves_state_unchanged_002', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_add_non_positive_quantity_leaves_state_unchanged_002');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      expect(cart.add(1, 1000, 0)).assertEqual(2);
      expect(cart.add(1, 1000, -3)).assertEqual(2);
      expect(cart.add(9, 1000, 0)).assertEqual(0);
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.quantityOf(1)).assertEqual(2);
      expect(cart.totalQuantity()).assertEqual(2);
      expect(cart.subtotal().cents()).assertEqual(2000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0030
     * @tc.name      operation_replay_cart_repeated_remove_is_idempotent_003
     * @tc.desc      Verify the first removal succeeds and every later removal returns false.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_repeated_remove_is_idempotent_003', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_repeated_remove_is_idempotent_003');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 1);
      expect(cart.remove(1)).assertTrue();
      expect(cart.remove(1)).assertFalse();
      expect(cart.remove(99)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.contains(1)).assertFalse();
      expect(cart.contains(2)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(500);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0040
     * @tc.name      operation_replay_cart_set_selected_same_value_is_idempotent_004
     * @tc.desc      Verify repeated selection assignments produce the same subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_set_selected_same_value_is_idempotent_004', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_set_selected_same_value_is_idempotent_004');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      expect(cart.setSelected(1, true)).assertTrue();
      expect(cart.setSelected(1, true)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(3500);
      expect(cart.setSelected(1, false)).assertTrue();
      expect(cart.setSelected(1, false)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(1500);
      expect(cart.setSelected(99, false)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0050
     * @tc.name      operation_replay_cart_toggle_selected_even_times_restores_state_005
     * @tc.desc      Verify an even number of selection toggles restores the original total.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_toggle_selected_even_times_restores_state_005', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_toggle_selected_even_times_restores_state_005');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      let before: number = cart.subtotal().cents();
      expect(cart.toggleSelected(1)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(before - 2000);
      expect(cart.toggleSelected(1)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(before);
      expect(cart.toggleSelected(1)).assertTrue();
      expect(cart.toggleSelected(1)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(before);
      expect(cart.toggleSelected(99)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0060
     * @tc.name      operation_replay_cart_add_order_does_not_change_subtotal_006
     * @tc.desc      Verify inserting two different goods in either order gives equal totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_add_order_does_not_change_subtotal_006', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_add_order_does_not_change_subtotal_006');
      let first: Cart = new Cart();
      first.add(1, 1000, 2);
      first.add(2, 500, 3);
      let second: Cart = new Cart();
      second.add(2, 500, 3);
      second.add(1, 1000, 2);
      expect(first.allLinesSubtotal().cents()).assertEqual(second.allLinesSubtotal().cents());
      expect(first.allLinesSubtotal().cents()).assertEqual(3500);
      expect(first.totalQuantity()).assertEqual(second.totalQuantity());
      expect(first.quantityOf(1)).assertEqual(second.quantityOf(1));
      expect(first.quantityOf(2)).assertEqual(second.quantityOf(2));
      expect(first.distinctCount()).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0070
     * @tc.name      operation_replay_cart_add_split_equals_single_add_007
     * @tc.desc      Verify two incremental adds equal one combined add of the same goods.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_add_split_equals_single_add_007', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_add_split_equals_single_add_007');
      let incremental: Cart = new Cart();
      incremental.add(1, 1000, 2);
      incremental.add(1, 1000, 3);
      let single: Cart = new Cart();
      single.add(1, 1000, 5);
      expect(incremental.quantityOf(1)).assertEqual(5);
      expect(single.quantityOf(1)).assertEqual(5);
      expect(incremental.subtotal().cents()).assertEqual(single.subtotal().cents());
      expect(incremental.subtotal().cents()).assertEqual(5000);
      expect(incremental.distinctCount()).assertEqual(1);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0080
     * @tc.name      operation_replay_cart_increase_then_decrease_returns_to_original_008
     * @tc.desc      Verify an increase followed by the same decrease restores the quantity.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_increase_then_decrease_returns_to_original_008', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_increase_then_decrease_returns_to_original_008');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 3);
      expect(cart.increase(1, 2)).assertEqual(5);
      expect(cart.decrease(1, 2)).assertEqual(3);
      expect(cart.quantityOf(1)).assertEqual(3);
      expect(cart.subtotal().cents()).assertEqual(3000);
      expect(cart.increase(99, 1)).assertEqual(0);
      expect(cart.decrease(99, 1)).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0090
     * @tc.name      operation_replay_cart_selection_and_quantity_updates_commute_009
     * @tc.desc      Verify selection and quantity changes commute for subtotals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_selection_and_quantity_updates_commute_009', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_selection_and_quantity_updates_commute_009');
      let first: Cart = new Cart();
      first.add(1, 1000, 2);
      first.setQuantity(1, 4);
      first.setSelected(1, false);
      let second: Cart = new Cart();
      second.add(1, 1000, 2);
      second.setSelected(1, false);
      second.setQuantity(1, 4);
      expect(first.quantityOf(1)).assertEqual(second.quantityOf(1));
      expect(first.selectedQuantity()).assertEqual(second.selectedQuantity());
      expect(first.subtotal().cents()).assertEqual(second.subtotal().cents());
      expect(first.selectedQuantity()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0100
     * @tc.name      operation_replay_cart_merge_is_commutative_below_cap_010
     * @tc.desc      Verify merging two carts below the quantity cap is order independent.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_merge_is_commutative_below_cap_010', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_merge_is_commutative_below_cap_010');
      let left: Cart = new Cart();
      left.add(1, 1000, 2);
      left.add(2, 500, 1);
      let right: Cart = new Cart();
      right.add(1, 1000, 3);
      right.add(3, 200, 4);
      let lr: Cart = Cart.fromLines(left.allLines());
      let rl: Cart = Cart.fromLines(right.allLines());
      lr.merge(right);
      rl.merge(left);
      expect(lr.quantityOf(1)).assertEqual(rl.quantityOf(1));
      expect(lr.quantityOf(2)).assertEqual(rl.quantityOf(2));
      expect(lr.quantityOf(3)).assertEqual(rl.quantityOf(3));
      expect(lr.allLinesSubtotal().cents()).assertEqual(rl.allLinesSubtotal().cents());
      expect(lr.allLinesSubtotal().cents()).assertEqual(6300);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0110
     * @tc.name      operation_replay_cart_merge_self_is_doubling_011
     * @tc.desc      Verify merging a cart with its own copy doubles each line quantity.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_merge_self_is_doubling_011', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_merge_self_is_doubling_011');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 3);
      cart.add(2, 500, 4);
      let clone: Cart = Cart.fromLines(cart.allLines());
      cart.merge(clone);
      expect(cart.quantityOf(1)).assertEqual(6);
      expect(cart.quantityOf(2)).assertEqual(8);
      expect(cart.subtotal().cents()).assertEqual(10000);
      expect(cart.distinctCount()).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0120
     * @tc.name      operation_replay_cart_snapshot_restore_preserves_lines_and_selection_012
     * @tc.desc      Verify a restored snapshot keeps quantities and selection flags.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_snapshot_restore_preserves_lines_and_selection_012', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_snapshot_restore_preserves_lines_and_selection_012');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      cart.setSelected(2, false);
      let restored: Cart = Cart.restore(cart.snapshot());
      expect(restored.distinctCount()).assertEqual(2);
      expect(restored.quantityOf(1)).assertEqual(2);
      expect(restored.quantityOf(2)).assertEqual(3);
      expect(restored.allLinesSubtotal().cents()).assertEqual(3500);
      expect(restored.subtotal().cents()).assertEqual(2000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0130
     * @tc.name      operation_replay_cart_snapshot_is_detached_from_live_cart_013
     * @tc.desc      Verify later mutations of the live cart do not alter an earlier snapshot.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_snapshot_is_detached_from_live_cart_013', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_snapshot_is_detached_from_live_cart_013');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      let snap: CartSnapshot = cart.snapshot();
      cart.setQuantity(1, 7);
      cart.clear();
      expect(snap.lines.length).assertEqual(1);
      expect(snap.lines[0].quantity).assertEqual(2);
      expect(Cart.restore(snap).quantityOf(1)).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0140
     * @tc.name      operation_replay_cart_restore_is_detached_from_snapshot_014
     * @tc.desc      Verify mutating a restored cart does not alter the snapshot or the source.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_restore_is_detached_from_snapshot_014', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_restore_is_detached_from_snapshot_014');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      let snap: CartSnapshot = cart.snapshot();
      let restored: Cart = Cart.restore(snap);
      restored.setQuantity(1, 9);
      expect(snap.lines[0].quantity).assertEqual(2);
      expect(cart.quantityOf(1)).assertEqual(2);
      expect(restored.quantityOf(1)).assertEqual(9);
      expect(restored.subtotal().cents()).assertEqual(9000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0150
     * @tc.name      operation_replay_cart_clear_then_restore_rebuilds_same_totals_015
     * @tc.desc      Verify restoring a snapshot after clear rebuilds identical totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_clear_then_restore_rebuilds_same_totals_015', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_clear_then_restore_rebuilds_same_totals_015');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      let snap: CartSnapshot = cart.snapshot();
      let expected: number = cart.allLinesSubtotal().cents();
      cart.clear();
      expect(cart.isEmpty()).assertTrue();
      let restored: Cart = Cart.restore(snap);
      expect(restored.allLinesSubtotal().cents()).assertEqual(expected);
      expect(restored.subtotal().cents()).assertEqual(expected);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0160
     * @tc.name      operation_replay_cart_from_lines_copies_input_lines_016
     * @tc.desc      Verify building a cart from lines detaches it from the caller array.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_from_lines_copies_input_lines_016', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_from_lines_copies_input_lines_016');
      let lines: CartLine[] = [new CartLine(1, 1000, 2, true)];
      let cart: Cart = Cart.fromLines(lines);
      lines[0].quantity = 99;
      expect(cart.quantityOf(1)).assertEqual(2);
      expect(cart.subtotal().cents()).assertEqual(2000);
      let fetched: CartLine | undefined = cart.lineAt(0);
      expect(fetched !== undefined).assertTrue();
      if (fetched !== undefined) {
        expect(fetched.quantity).assertEqual(cart.quantityOf(1));
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0170
     * @tc.name      operation_replay_cart_subtotal_never_exceeds_all_lines_subtotal_017
     * @tc.desc      Verify selected subtotal stays within the all-lines subtotal bound.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_subtotal_never_exceeds_all_lines_subtotal_017', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_subtotal_never_exceeds_all_lines_subtotal_017');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      expect(cart.subtotal().cents() <= cart.allLinesSubtotal().cents()).assertTrue();
      cart.setAllSelected(false);
      expect(cart.subtotal().cents()).assertEqual(0);
      expect(cart.allLinesSubtotal().cents()).assertEqual(3500);
      cart.setAllSelected(true);
      expect(cart.subtotal().cents()).assertEqual(cart.allLinesSubtotal().cents());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0180
     * @tc.name      operation_replay_cart_toggle_selection_delta_equals_line_total_018
     * @tc.desc      Verify toggling a line changes the subtotal by exactly that line total.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_toggle_selection_delta_equals_line_total_018', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_toggle_selection_delta_equals_line_total_018');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      let before: number = cart.subtotal().cents();
      expect(cart.toggleSelected(1)).assertTrue();
      expect(before - cart.subtotal().cents()).assertEqual(2000);
      expect(cart.toggleSelected(1)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(before);
      expect(cart.toggleSelected(2)).assertTrue();
      expect(before - cart.subtotal().cents()).assertEqual(1500);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0190
     * @tc.name      operation_replay_cart_deselect_all_makes_subtotal_and_payable_zero_019
     * @tc.desc      Verify an unselected cart has zero subtotal and zero payable amount.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_cart_deselect_all_makes_subtotal_and_payable_zero_019', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_deselect_all_makes_subtotal_and_payable_zero_019');
      let cart: Cart = new Cart();
      cart.add(1, 1000, 2);
      cart.add(2, 500, 3);
      cart.setAllSelected(false);
      expect(cart.subtotal().isZero()).assertTrue();
      expect(cart.selectedQuantity()).assertEqual(0);
      expect(cart.payable(defaultCouponBook()).isZero()).assertTrue();
      expect(cart.allLinesSubtotal().cents()).assertEqual(3500);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0200
     * @tc.name      operation_replay_cart_payable_matches_independent_coupon_formula_020
     * @tc.desc      Verify cart payable equals an independent best-discount calculation.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('operation_replay_cart_payable_matches_independent_coupon_formula_020', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_payable_matches_independent_coupon_formula_020');
      let book: CouponBook = defaultCouponBook();
      for (let qty: number = 1; qty <= 8; qty++) {
        let cart: Cart = new Cart();
        cart.add(1, 1000, qty);
        let sub: Money = cart.subtotal();
        let expected: Money = sub.subtract(book.bestDiscount(sub)).clampAtZero();
        expect(cart.payable(book).cents()).assertEqual(expected.cents());
        expect(cart.totalWithCoupon(book).cents()).assertEqual(book.bestDiscount(sub).cents());
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0210
     * @tc.name      operation_replay_cart_coupon_threshold_boundary_is_exact_021
     * @tc.desc      Verify a coupon becomes usable exactly at its threshold in cents.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('operation_replay_cart_coupon_threshold_boundary_is_exact_021', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_coupon_threshold_boundary_is_exact_021');
      let book: CouponBook = new CouponBook([new Coupon('T', 'threshold', 10000, 2000)]);
      let below: Cart = new Cart();
      below.add(1, 9999, 1);
      expect(book.best(below.subtotal()) === undefined).assertTrue();
      expect(book.bestDiscount(below.subtotal()).isZero()).assertTrue();
      let exact: Cart = new Cart();
      exact.add(1, 10000, 1);
      let chosen: Coupon | undefined = book.best(exact.subtotal());
      expect(chosen !== undefined).assertTrue();
      if (chosen !== undefined) {
        expect(chosen.id).assertEqual('T');
      }
      expect(book.bestDiscount(exact.subtotal()).cents()).assertEqual(2000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0220
     * @tc.name      operation_replay_cart_payable_is_never_negative_022
     * @tc.desc      Verify a discount larger than the subtotal clamps the payable amount at zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('operation_replay_cart_payable_is_never_negative_022', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_cart_payable_is_never_negative_022');
      let book: CouponBook = new CouponBook([new Coupon('BIG', 'oversized', 0, 99999)]);
      let cart: Cart = new Cart();
      cart.add(1, 1000, 1);
      expect(cart.payable(book).cents()).assertEqual(0);
      expect(cart.payable(book).isNegative()).assertFalse();
      expect(cart.totalWithCoupon(book).cents()).assertEqual(99999);
      expect(cart.subtotal().cents()).assertEqual(1000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0230
     * @tc.name      operation_replay_money_addition_is_commutative_023
     * @tc.desc      Verify adding two money values in either order gives the same result.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_money_addition_is_commutative_023', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_addition_is_commutative_023');
      let left: Money = new Money(1234);
      let right: Money = new Money(5678);
      expect(left.add(right).cents()).assertEqual(right.add(left).cents());
      expect(left.add(right).cents()).assertEqual(6912);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0240
     * @tc.name      operation_replay_money_subtract_self_is_zero_024
     * @tc.desc      Verify subtracting a value from itself yields zero and subtracting zero is identity.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_money_subtract_self_is_zero_024', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_subtract_self_is_zero_024');
      let amount: Money = new Money(4567);
      expect(amount.subtract(amount).isZero()).assertTrue();
      expect(amount.subtract(Money.zero()).equals(amount)).assertTrue();
      expect(Money.zero().subtract(amount).cents()).assertEqual(-4567);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0250
     * @tc.name      operation_replay_money_multiply_distributes_over_addition_025
     * @tc.desc      Verify multiplying a sum equals summing the multiplied parts.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_money_multiply_distributes_over_addition_025', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_multiply_distributes_over_addition_025');
      let a: Money = new Money(1250);
      let b: Money = new Money(375);
      expect(a.add(b).multiply(3).cents()).assertEqual(a.multiply(3).add(b.multiply(3)).cents());
      expect(a.multiply(0).isZero()).assertTrue();
      expect(a.multiply(1).equals(a)).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0260
     * @tc.name      operation_replay_money_percentage_zero_and_hundred_are_identities_026
     * @tc.desc      Verify zero and one hundred percent act as absorbing and neutral elements.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_money_percentage_zero_and_hundred_are_identities_026', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_percentage_zero_and_hundred_are_identities_026');
      let amount: Money = new Money(2000);
      expect(amount.percentage(0).isZero()).assertTrue();
      expect(amount.percentage(100).equals(amount)).assertTrue();
      expect(amount.percentage(50).cents()).assertEqual(1000);
      expect(amount.percentage(25).cents()).assertEqual(500);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0270
     * @tc.name      operation_replay_money_clamp_at_zero_is_idempotent_027
     * @tc.desc      Verify clamping twice gives the same result as clamping once.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_money_clamp_at_zero_is_idempotent_027', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_clamp_at_zero_is_idempotent_027');
      let negative: Money = new Money(-4200);
      let once: Money = negative.clampAtZero();
      expect(once.isZero()).assertTrue();
      expect(once.clampAtZero().isZero()).assertTrue();
      let positive: Money = new Money(4200);
      expect(positive.clampAtZero().equals(positive)).assertTrue();
      expect(negative.isNegative()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0280
     * @tc.name      operation_replay_money_format_round_trips_through_cents_028
     * @tc.desc      Verify formatted currency strings reflect the exact cent value and sign.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_money_format_round_trips_through_cents_028', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_format_round_trips_through_cents_028');
      expect(new Money(12345).format()).assertEqual('¥123.45');
      expect(new Money(0).format()).assertEqual('¥0.00');
      expect(new Money(5).format()).assertEqual('¥0.05');
      expect(new Money(-5).format()).assertEqual('-¥0.05');
      expect(new Money(-12345).format()).assertEqual('-¥123.45');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0290
     * @tc.name      operation_replay_money_invalid_operations_throw_consistently_029
     * @tc.desc      Verify replaying invalid money operations always throws.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('operation_replay_money_invalid_operations_throw_consistently_029', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_money_invalid_operations_throw_consistently_029');
      let amount: Money = new Money(1000);
      expect(throwsSync(() => amount.multiply(-1))).assertTrue();
      expect(throwsSync(() => amount.percentage(-1))).assertTrue();
      expect(throwsSync(() => amount.percentage(101))).assertTrue();
      expect(throwsSync(() => new Money(Number.NaN))).assertTrue();
      expect(throwsSync(() => amount.multiply(2))).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0300
     * @tc.name      operation_replay_order_full_advance_sequence_visits_all_four_live_states_030
     * @tc.desc      Verify four advances walk the order through every live state in order.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_full_advance_sequence_visits_all_four_live_states_030', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_full_advance_sequence_visits_all_four_live_states_030');
      let order: Order = new Order(1, [new CartLine(1, 1000, 2, true)]);
      expect(order.state).assertEqual(OrderState.OBLIGATION);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_DELIVERY);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_RECEIVE);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_EVALUATE);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.COMPLETED);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0310
     * @tc.name      operation_replay_order_advance_is_idempotent_at_terminal_state_031
     * @tc.desc      Verify repeated advances on a completed order leave its state unchanged.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_advance_is_idempotent_at_terminal_state_031', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_advance_is_idempotent_at_terminal_state_031');
      let order: Order = new Order(2, [new CartLine(1, 1000, 1, true)], OrderState.COMPLETED);
      expect(order.advance()).assertFalse();
      expect(order.advance()).assertFalse();
      expect(order.state).assertEqual(OrderState.COMPLETED);
      expect(order.stateLabel()).assertEqual('completed');
      expect(order.isFinal()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0320
     * @tc.name      operation_replay_order_cancel_is_idempotent_after_success_032
     * @tc.desc      Verify cancelling twice does not change the cancelled state or totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_cancel_is_idempotent_after_success_032', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_cancel_is_idempotent_after_success_032');
      let order: Order = new Order(3, [new CartLine(1, 1000, 2, true)]);
      expect(order.canCancel()).assertTrue();
      expect(order.cancel()).assertTrue();
      expect(order.cancel()).assertFalse();
      expect(order.advance()).assertFalse();
      expect(order.state).assertEqual(OrderState.CANCELLED);
      expect(order.stateLabel()).assertEqual('cancelled');
      expect(order.isFinal()).assertTrue();
      expect(order.total().cents()).assertEqual(2000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0330
     * @tc.name      operation_replay_order_refund_is_idempotent_after_success_033
     * @tc.desc      Verify refunding twice does not change the refund state or totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_refund_is_idempotent_after_success_033', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_refund_is_idempotent_after_success_033');
      let order: Order = new Order(4, [new CartLine(1, 500, 3, true)], OrderState.WAIT_RECEIVE);
      expect(order.canRefund()).assertTrue();
      expect(order.refund()).assertTrue();
      expect(order.refund()).assertFalse();
      expect(order.advance()).assertFalse();
      expect(order.state).assertEqual(OrderState.REFUND);
      expect(order.stateLabel()).assertEqual('refund');
      expect(order.isFinal()).assertTrue();
      expect(order.quantity()).assertEqual(3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0340
     * @tc.name      operation_replay_order_cancel_and_refund_are_mutually_exclusive_034
     * @tc.desc      Verify cancel and refund are only allowed in their own state windows.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('operation_replay_order_cancel_and_refund_are_mutually_exclusive_034', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_cancel_and_refund_are_mutually_exclusive_034');
      let early: Order = new Order(5, [new CartLine(1, 100, 1, true)], OrderState.OBLIGATION);
      expect(early.refund()).assertFalse();
      let delivery: Order = new Order(6, [new CartLine(1, 100, 1, true)], OrderState.WAIT_DELIVERY);
      expect(delivery.refund()).assertFalse();
      let receive: Order = new Order(7, [new CartLine(1, 100, 1, true)], OrderState.WAIT_RECEIVE);
      expect(receive.cancel()).assertFalse();
      let evaluate: Order = new Order(8, [new CartLine(1, 100, 1, true)], OrderState.WAIT_EVALUATE);
      expect(evaluate.cancel()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0350
     * @tc.name      operation_replay_order_center_counts_sum_to_total_after_transitions_035
     * @tc.desc      Verify category counts always sum to the total after state transitions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_center_counts_sum_to_total_after_transitions_035', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_center_counts_sum_to_total_after_transitions_035');
      let lines: CartLine[] = [new CartLine(1, 1000, 1, true)];
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.OBLIGATION, 10),
        new Order(2, lines, OrderState.WAIT_DELIVERY, 20),
        new Order(3, lines, OrderState.WAIT_RECEIVE, 30)
      ]);
      let before: OrderCounts = center.counts();
      let beforeSum: number = before.obligation + before.waitDelivery + before.waitReceive +
        before.waitEvaluate + before.refund + before.completed + before.cancelled;
      expect(beforeSum).assertEqual(before.total);
      expect(before.total).assertEqual(3);
      center.all()[0].advance();
      center.all()[1].refund();
      let after: OrderCounts = center.counts();
      let afterSum: number = after.obligation + after.waitDelivery + after.waitReceive +
        after.waitEvaluate + after.refund + after.completed + after.cancelled;
      expect(afterSum).assertEqual(after.total);
      expect(after.waitDelivery).assertEqual(1);
      expect(after.refund).assertEqual(1);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0360
     * @tc.name      operation_replay_order_center_spent_excludes_cancelled_and_refunded_036
     * @tc.desc      Verify spent drops cancelled and refunded orders but keeps other states.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_center_spent_excludes_cancelled_and_refunded_036', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_center_spent_excludes_cancelled_and_refunded_036');
      let lines: CartLine[] = [new CartLine(1, 1000, 2, true)];
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.OBLIGATION, 1),
        new Order(2, lines, OrderState.CANCELLED, 2),
        new Order(3, lines, OrderState.REFUND, 3)
      ]);
      expect(center.spent().cents()).assertEqual(2000);
      center.all()[0].advance();
      center.all()[0].advance();
      expect(center.spent().cents()).assertEqual(2000);
      expect(center.size()).assertEqual(3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0370
     * @tc.name      operation_replay_order_center_by_state_partitions_all_orders_037
     * @tc.desc      Verify the per-state result lists form an exact partition of all orders.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_center_by_state_partitions_all_orders_037', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_center_by_state_partitions_all_orders_037');
      let lines: CartLine[] = [new CartLine(1, 100, 1, true)];
      let states: OrderState[] = [
        OrderState.OBLIGATION, OrderState.WAIT_DELIVERY, OrderState.WAIT_RECEIVE,
        OrderState.WAIT_EVALUATE, OrderState.REFUND, OrderState.COMPLETED, OrderState.CANCELLED
      ];
      let orders: Order[] = [];
      for (let index: number = 0; index < states.length; index++) {
        orders.push(new Order(index + 1, lines, states[index], index));
      }
      let center: OrderCenter = new OrderCenter(orders);
      let covered: number = 0;
      for (let index: number = 0; index < states.length; index++) {
        let group: Order[] = center.byState(states[index]);
        expect(group.length).assertEqual(1);
        expect(group[0].state).assertEqual(states[index]);
        covered += group.length;
      }
      expect(covered).assertEqual(center.size());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0380
     * @tc.name      operation_replay_order_center_latest_prefers_greatest_created_at_038
     * @tc.desc      Verify latest stays stable when creation timestamps are replayed.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_order_center_latest_prefers_greatest_created_at_038', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_order_center_latest_prefers_greatest_created_at_038');
      let lines: CartLine[] = [new CartLine(1, 100, 1, true)];
      let empty: OrderCenter = new OrderCenter([]);
      expect(empty.latest() === undefined).assertTrue();
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.OBLIGATION, 100),
        new Order(2, lines, OrderState.OBLIGATION, 300),
        new Order(3, lines, OrderState.OBLIGATION, 300)
      ]);
      let latest: Order | undefined = center.latest();
      expect(latest !== undefined).assertTrue();
      if (latest !== undefined) {
        expect(latest.id).assertEqual(2);
        expect(latest.createdAt).assertEqual(300);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0390
     * @tc.name      operation_replay_user_account_add_points_is_additive_and_non_positive_is_no_op_039
     * @tc.desc      Verify repeated positive point grants accumulate and other grants are ignored.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_user_account_add_points_is_additive_and_non_positive_is_no_op_039', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_user_account_add_points_is_additive_and_non_positive_is_no_op_039');
      let account: UserAccount = new UserAccount('member', 100, 2, []);
      expect(account.addPoints(50)).assertEqual(150);
      expect(account.addPoints(50)).assertEqual(200);
      expect(account.addPoints(0)).assertEqual(200);
      expect(account.addPoints(-10)).assertEqual(200);
      expect(account.points).assertEqual(200);
      expect(account.pointsValue().cents()).assertEqual(20000);
      expect(account.levelName()).assertEqual('silver');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0400
     * @tc.name      operation_replay_user_account_redeem_is_idempotent_when_invalid_040
     * @tc.desc      Verify invalid redemptions never change the point balance.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_user_account_redeem_is_idempotent_when_invalid_040', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_user_account_redeem_is_idempotent_when_invalid_040');
      let account: UserAccount = new UserAccount('member', 250, 1, []);
      expect(account.redeem(0)).assertFalse();
      expect(account.redeem(-5)).assertFalse();
      expect(account.redeem(251)).assertFalse();
      expect(account.points).assertEqual(250);
      expect(account.redeem(250)).assertTrue();
      expect(account.redeem(250)).assertFalse();
      expect(account.points).assertEqual(0);
      expect(account.pointsValue().isZero()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_OPERATION_REPLAY_0410
     * @tc.name      operation_replay_user_account_points_value_tracks_floor_to_yuan_041
     * @tc.desc      Verify point conversion rounds down to whole yuan on every replay.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('operation_replay_user_account_points_value_tracks_floor_to_yuan_041', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: operation_replay_user_account_points_value_tracks_floor_to_yuan_041');
      let account: UserAccount = new UserAccount('member', 0, 1, []);
      expect(account.addPoints(99)).assertEqual(99);
      expect(account.pointsValue().cents()).assertEqual(0);
      expect(account.addPoints(1)).assertEqual(100);
      expect(account.pointsValue().cents()).assertEqual(100);
      expect(account.addPoints(149)).assertEqual(249);
      expect(account.pointsValue().cents()).assertEqual(200);
    });
  });
}
