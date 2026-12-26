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
import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import {
  Cart,
  CartLine,
  Coupon,
  CouponBook,
  Money,
  Order,
  OrderCenter,
  OrderState,
  UserAccount
} from '../Shared/ShopModel';
import {
  cartLine,
  defaultCouponBook,
  emptyCouponBook
} from '../Shared/TestData';
import { yieldToEventLoop } from '../Shared/TestDriver';

const DOMAIN: number = 0x0000;
const TAG: string = 'OrangeShoppingTest';

const MAX_CART_QUANTITY: number = 99;

/** Independent arithmetic path so payable is never compared with itself. */
function expectedPayable(subtotalCents: number, book: CouponBook): number {
  let best: number = 0;
  let all: Coupon[] = book.all();
  for (let index: number = 0; index < all.length; index++) {
    let coupon: Coupon = all[index];
    if (subtotalCents >= coupon.thresholdCents && coupon.discountCents > best) {
      best = coupon.discountCents;
    }
  }
  let payable: number = subtotalCents - best;
  return payable < 0 ? 0 : payable;
}

/** Sum of line totals recomputed without touching Money helpers. */
function rawLineSum(lines: CartLine[], selectedOnly: boolean): number {
  let total: number = 0;
  for (let index: number = 0; index < lines.length; index++) {
    let line: CartLine = lines[index];
    if (!selectedOnly || line.selected) {
      total += line.unitPriceCents * line.quantity;
    }
  }
  return total;
}

export default function checkoutBoundaryTest() {
  describe('OrangeShoppingCheckoutBoundary', () => {
    beforeAll(() => {
      hilog.info(DOMAIN, TAG, '%{public}s', 'checkout boundary suite prepared');
    });

    afterEach(async () => {
      await yieldToEventLoop();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0010
     * @tc.name      checkout_boundary_empty_cart_subtotal_and_payable_zero_001
     * @tc.desc      Verify a fresh cart has no lines and zero subtotal, all-lines subtotal and payable.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_empty_cart_subtotal_and_payable_zero_001', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_empty_cart_subtotal_and_payable_zero_001');
      let cart: Cart = new Cart();
      let book: CouponBook = defaultCouponBook();
      expect(cart.isEmpty()).assertTrue();
      expect(cart.distinctCount()).assertEqual(0);
      expect(cart.totalQuantity()).assertEqual(0);
      expect(cart.selectedQuantity()).assertEqual(0);
      expect(cart.allLines().length).assertEqual(0);
      expect(cart.selectedLines().length).assertEqual(0);
      expect(cart.subtotal().cents()).assertEqual(0);
      expect(cart.allLinesSubtotal().cents()).assertEqual(0);
      expect(cart.totalWithCoupon(book).cents()).assertEqual(0);
      expect(cart.payable(book).cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0020
     * @tc.name      checkout_boundary_zero_quantity_add_leaves_cart_empty_002
     * @tc.desc      Verify adding zero quantity never creates a cart line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_zero_quantity_add_leaves_cart_empty_002', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_zero_quantity_add_leaves_cart_empty_002');
      let cart: Cart = new Cart();
      expect(cart.add(4, 8900, 0, 20)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.contains(4)).assertFalse();
      expect(cart.subtotal().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0030
     * @tc.name      checkout_boundary_negative_quantity_add_leaves_cart_empty_003
     * @tc.desc      Verify negative quantity is ignored rather than throwing or corrupting the cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_negative_quantity_add_leaves_cart_empty_003', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_negative_quantity_add_leaves_cart_empty_003');
      let cart: Cart = new Cart();
      expect(cart.add(4, 8900, -3, 20)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.quantityOf(4)).assertEqual(0);
      expect(cart.subtotal().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0040
     * @tc.name      checkout_boundary_zero_stock_add_leaves_cart_empty_004
     * @tc.desc      Verify an out-of-stock goods entry cannot be added to the cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_zero_stock_add_leaves_cart_empty_004', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_zero_stock_add_leaves_cart_empty_004');
      let cart: Cart = new Cart();
      expect(cart.add(6, 19900, 2, 0)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.contains(6)).assertFalse();
      expect(cart.subtotal().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0050
     * @tc.name      checkout_boundary_negative_stock_add_leaves_cart_empty_005
     * @tc.desc      Verify negative stock is treated the same as zero stock on add.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_negative_stock_add_leaves_cart_empty_005', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_negative_stock_add_leaves_cart_empty_005');
      let cart: Cart = new Cart();
      expect(cart.add(6, 19900, 2, -5)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.distinctCount()).assertEqual(0);
      expect(cart.totalQuantity()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0060
     * @tc.name      checkout_boundary_add_clamps_quantity_to_available_stock_006
     * @tc.desc      Verify requested quantity above available stock is clamped to stock.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_add_clamps_quantity_to_available_stock_006', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_add_clamps_quantity_to_available_stock_006');
      let cart: Cart = new Cart();
      expect(cart.add(4, 8900, 10, 3)).assertEqual(3);
      expect(cart.quantityOf(4)).assertEqual(3);
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(3 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0070
     * @tc.name      checkout_boundary_add_clamps_quantity_to_max_cart_quantity_007
     * @tc.desc      Verify requested quantity above the per-line cap is clamped to 99.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_add_clamps_quantity_to_max_cart_quantity_007', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_add_clamps_quantity_to_max_cart_quantity_007');
      let cart: Cart = new Cart();
      expect(cart.add(4, 8900, 500, 99)).assertEqual(MAX_CART_QUANTITY);
      expect(cart.quantityOf(4)).assertEqual(MAX_CART_QUANTITY);
      expect(cart.subtotal().cents()).assertEqual(MAX_CART_QUANTITY * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0080
     * @tc.name      checkout_boundary_add_existing_line_accumulates_then_clamps_008
     * @tc.desc      Verify repeated adds accumulate until stock clamps the resulting quantity.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_add_existing_line_accumulates_then_clamps_008', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_add_existing_line_accumulates_then_clamps_008');
      let cart: Cart = new Cart();
      expect(cart.add(4, 8900, 2, 5)).assertEqual(2);
      expect(cart.add(4, 8900, 6, 5)).assertEqual(5);
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.quantityOf(4)).assertEqual(5);
      expect(cart.subtotal().cents()).assertEqual(5 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0090
     * @tc.name      checkout_boundary_add_non_positive_to_existing_line_keeps_quantity_009
     * @tc.desc      Verify a non-positive add leaves an existing line untouched and returns its quantity.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_add_non_positive_to_existing_line_keeps_quantity_009', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_add_non_positive_to_existing_line_keeps_quantity_009');
      let cart: Cart = new Cart();
      cart.add(4, 8900, 2, 5);
      expect(cart.add(4, 8900, -1, 5)).assertEqual(2);
      expect(cart.add(4, 8900, 0, 5)).assertEqual(2);
      expect(cart.quantityOf(4)).assertEqual(2);
      expect(cart.subtotal().cents()).assertEqual(2 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0100
     * @tc.name      checkout_boundary_add_zero_stock_to_existing_line_keeps_quantity_010
     * @tc.desc      Verify zero stock on a repeat add does not remove an existing line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_add_zero_stock_to_existing_line_keeps_quantity_010', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_add_zero_stock_to_existing_line_keeps_quantity_010');
      let cart: Cart = new Cart();
      cart.add(4, 8900, 2, 5);
      expect(cart.add(4, 8900, 3, 0)).assertEqual(2);
      expect(cart.contains(4)).assertTrue();
      expect(cart.quantityOf(4)).assertEqual(2);
      expect(cart.subtotal().cents()).assertEqual(2 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0110
     * @tc.name      checkout_boundary_set_quantity_zero_removes_line_011
     * @tc.desc      Verify setting a line quantity to zero removes that line from the cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_set_quantity_zero_removes_line_011', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_set_quantity_zero_removes_line_011');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2),
        cartLine(2, 129900, 1)
      ]);
      expect(cart.setQuantity(4, 0, 99)).assertEqual(0);
      expect(cart.contains(4)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(129900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0120
     * @tc.name      checkout_boundary_set_quantity_negative_removes_line_012
     * @tc.desc      Verify a negative target quantity also removes the line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_set_quantity_negative_removes_line_012', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_set_quantity_negative_removes_line_012');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2)]);
      expect(cart.setQuantity(4, -2, 99)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.quantityOf(4)).assertEqual(0);
      expect(cart.subtotal().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0130
     * @tc.name      checkout_boundary_set_quantity_clamps_to_stock_013
     * @tc.desc      Verify setQuantity clamps to the supplied stock ceiling.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_set_quantity_clamps_to_stock_013', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_set_quantity_clamps_to_stock_013');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 1)]);
      expect(cart.setQuantity(4, 12, 4)).assertEqual(4);
      expect(cart.quantityOf(4)).assertEqual(4);
      let line: CartLine | undefined = cart.lineAt(0);
      expect(line !== undefined).assertTrue();
      if (line !== undefined) {
        expect(line.quantity).assertEqual(4);
      }
      expect(cart.subtotal().cents()).assertEqual(4 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0140
     * @tc.name      checkout_boundary_set_quantity_clamps_to_max_cart_quantity_014
     * @tc.desc      Verify setQuantity never exceeds the cart per-line maximum.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_set_quantity_clamps_to_max_cart_quantity_014', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_set_quantity_clamps_to_max_cart_quantity_014');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 1)]);
      expect(cart.setQuantity(4, 200, 99)).assertEqual(MAX_CART_QUANTITY);
      expect(cart.quantityOf(4)).assertEqual(MAX_CART_QUANTITY);
      expect(cart.totalQuantity()).assertEqual(MAX_CART_QUANTITY);
      expect(cart.subtotal().cents()).assertEqual(MAX_CART_QUANTITY * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0150
     * @tc.name      checkout_boundary_set_quantity_missing_goods_returns_zero_015
     * @tc.desc      Verify setQuantity on an absent goods id is a no-op returning zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_set_quantity_missing_goods_returns_zero_015', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_set_quantity_missing_goods_returns_zero_015');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2)]);
      expect(cart.setQuantity(9, 3, 99)).assertEqual(0);
      expect(cart.contains(9)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(2 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0160
     * @tc.name      checkout_boundary_increase_missing_goods_returns_zero_016
     * @tc.desc      Verify increase on an absent goods id does not create a line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_increase_missing_goods_returns_zero_016', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_increase_missing_goods_returns_zero_016');
      let cart: Cart = new Cart();
      expect(cart.increase(4, 2, 99)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.increase(4, 1, 0)).assertEqual(0);
      expect(cart.distinctCount()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0170
     * @tc.name      checkout_boundary_decrease_missing_goods_returns_zero_017
     * @tc.desc      Verify decrease on an absent goods id does not create a line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_decrease_missing_goods_returns_zero_017', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_decrease_missing_goods_returns_zero_017');
      let cart: Cart = new Cart();
      expect(cart.decrease(4, 2, 99)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.decrease(4, -1, 99)).assertEqual(0);
      expect(cart.distinctCount()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0180
     * @tc.name      checkout_boundary_decrease_to_zero_removes_line_018
     * @tc.desc      Verify decreasing a line down to zero removes it from the cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_decrease_to_zero_removes_line_018', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_decrease_to_zero_removes_line_018');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2),
        cartLine(2, 129900, 1)
      ]);
      expect(cart.decrease(4, 2, 99)).assertEqual(0);
      expect(cart.contains(4)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(129900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0190
     * @tc.name      checkout_boundary_decrease_clamped_by_stock_bound_019
     * @tc.desc      Verify a negative decrease delta is clamped by the stock ceiling.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_decrease_clamped_by_stock_bound_019', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_decrease_clamped_by_stock_bound_019');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2)]);
      expect(cart.decrease(4, -50, 3)).assertEqual(3);
      expect(cart.quantityOf(4)).assertEqual(3);
      expect(cart.subtotal().cents()).assertEqual(3 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0200
     * @tc.name      checkout_boundary_remove_existing_and_missing_lines_020
     * @tc.desc      Verify remove reports whether a line existed and leaves other lines intact.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_remove_existing_and_missing_lines_020', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_remove_existing_and_missing_lines_020');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2),
        cartLine(2, 129900, 1)
      ]);
      expect(cart.remove(4)).assertTrue();
      expect(cart.remove(4)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.quantityOf(2)).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(129900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0210
     * @tc.name      checkout_boundary_clear_resets_all_totals_and_flags_021
     * @tc.desc      Verify clear removes every line and resets all derived totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_clear_resets_all_totals_and_flags_021', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_clear_resets_all_totals_and_flags_021');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2, true),
        cartLine(2, 129900, 1, false)
      ]);
      cart.clear();
      expect(cart.isEmpty()).assertTrue();
      expect(cart.totalQuantity()).assertEqual(0);
      expect(cart.selectedQuantity()).assertEqual(0);
      expect(cart.isAllSelected()).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(0);
      expect(cart.allLinesSubtotal().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0220
     * @tc.name      checkout_boundary_toggle_selected_flips_line_membership_022
     * @tc.desc      Verify toggling selection changes selected quantity and subtotal consistently.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_toggle_selected_flips_line_membership_022', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_toggle_selected_flips_line_membership_022');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2, true),
        cartLine(2, 129900, 1, true)
      ]);
      expect(cart.toggleSelected(4)).assertFalse();
      expect(cart.selectedQuantity()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(129900);
      expect(cart.allLinesSubtotal().cents()).assertEqual(129900 + 2 * 8900);
      expect(cart.toggleSelected(4)).assertTrue();
      expect(cart.selectedQuantity()).assertEqual(3);
      expect(cart.subtotal().cents()).assertEqual(129900 + 2 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0230
     * @tc.name      checkout_boundary_set_all_selected_updates_every_line_023
     * @tc.desc      Verify setAllSelected drives both the flag and the selected subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_set_all_selected_updates_every_line_023', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_set_all_selected_updates_every_line_023');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2, true),
        cartLine(2, 129900, 1, false)
      ]);
      cart.setAllSelected(false);
      expect(cart.isAllSelected()).assertFalse();
      expect(cart.selectedLines().length).assertEqual(0);
      expect(cart.selectedQuantity()).assertEqual(0);
      expect(cart.subtotal().cents()).assertEqual(0);
      cart.setAllSelected(true);
      expect(cart.isAllSelected()).assertTrue();
      expect(cart.selectedLines().length).assertEqual(2);
      expect(cart.subtotal().cents()).assertEqual(129900 + 2 * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0240
     * @tc.name      checkout_boundary_is_all_selected_true_for_empty_cart_024
     * @tc.desc      Verify an empty cart satisfies the all-selected invariant vacuously.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_is_all_selected_true_for_empty_cart_024', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_is_all_selected_true_for_empty_cart_024');
      let cart: Cart = new Cart();
      expect(cart.isAllSelected()).assertTrue();
      cart.add(4, 8900, 1, 10);
      expect(cart.isAllSelected()).assertTrue();
      cart.setSelected(4, false);
      expect(cart.isAllSelected()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0250
     * @tc.name      checkout_boundary_selected_subtotal_excludes_unselected_lines_025
     * @tc.desc      Verify subtotal only sums selected lines while allLinesSubtotal sums everything.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_selected_subtotal_excludes_unselected_lines_025', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_selected_subtotal_excludes_unselected_lines_025');
      let cart: Cart = Cart.fromLines([
        cartLine(4, 8900, 2, true),
        cartLine(2, 129900, 1, false),
        cartLine(7, 15900, 3, true)
      ]);
      let expectedSelected: number = 2 * 8900 + 3 * 15900;
      let expectedAll: number = expectedSelected + 129900;
      expect(cart.subtotal().cents()).assertEqual(expectedSelected);
      expect(cart.allLinesSubtotal().cents()).assertEqual(expectedAll);
      expect(rawLineSum(cart.selectedLines(), true)).assertEqual(expectedSelected);
      expect(rawLineSum(cart.allLines(), false)).assertEqual(expectedAll);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0260
     * @tc.name      checkout_boundary_coupon_threshold_exact_boundary_is_usable_026
     * @tc.desc      Verify a coupon becomes usable exactly at its threshold cent.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_coupon_threshold_exact_boundary_is_usable_026', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_coupon_threshold_exact_boundary_is_usable_026');
      let coupon: Coupon = new Coupon('T100', 'one hundred threshold', 10000, 1000);
      expect(coupon.isUsableFor(10000)).assertTrue();
      expect(coupon.isUsableFor(10001)).assertTrue();
      expect(coupon.isUsableFor(9999)).assertFalse();
      expect(coupon.apply(new Money(10000)).cents()).assertEqual(9000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0270
     * @tc.name      checkout_boundary_coupon_threshold_one_cent_below_not_usable_027
     * @tc.desc      Verify a subtotal one cent below threshold receives no discount.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_coupon_threshold_one_cent_below_not_usable_027', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_coupon_threshold_one_cent_below_not_usable_027');
      let book: CouponBook = new CouponBook([new Coupon('T100', 'threshold', 10000, 1000)]);
      let subtotal: Money = new Money(9999);
      expect(book.applicable(subtotal).length).assertEqual(0);
      expect(book.best(subtotal) === undefined).assertTrue();
      expect(book.bestDiscount(subtotal).cents()).assertEqual(0);
      expect(book.payable(subtotal).cents()).assertEqual(9999);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0280
     * @tc.name      checkout_boundary_coupon_discount_exceeds_subtotal_clamps_zero_028
     * @tc.desc      Verify an oversized coupon cannot drive payable below zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_coupon_discount_exceeds_subtotal_clamps_zero_028', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_coupon_discount_exceeds_subtotal_clamps_zero_028');
      let book: CouponBook = new CouponBook([new Coupon('BIG', 'oversized', 0, 500000)]);
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2)]);
      expect(cart.subtotal().cents()).assertEqual(17800);
      expect(book.bestDiscount(cart.subtotal()).cents()).assertEqual(500000);
      expect(book.payable(cart.subtotal()).cents()).assertEqual(0);
      expect(cart.payable(book).cents()).assertEqual(0);
      expect(cart.payable(book).isNegative()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0290
     * @tc.name      checkout_boundary_coupon_book_empty_payable_equals_subtotal_029
     * @tc.desc      Verify an empty coupon book leaves payable identical to the subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_coupon_book_empty_payable_equals_subtotal_029', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_coupon_book_empty_payable_equals_subtotal_029');
      let book: CouponBook = emptyCouponBook();
      let cart: Cart = Cart.fromLines([cartLine(0, 499900, 1), cartLine(4, 8900, 3)]);
      let subtotal: number = 499900 + 3 * 8900;
      expect(book.size()).assertEqual(0);
      expect(book.best(cart.subtotal())).assertUndefined();
      expect(book.bestDiscount(cart.subtotal()).cents()).assertEqual(0);
      expect(cart.payable(book).cents()).assertEqual(subtotal);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0300
     * @tc.name      checkout_boundary_coupon_book_best_picks_largest_usable_discount_030
     * @tc.desc      Verify the coupon book selects the largest usable discount rather than the first.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_coupon_book_best_picks_largest_usable_discount_030', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_coupon_book_best_picks_largest_usable_discount_030');
      let book: CouponBook = new CouponBook([
        new Coupon('C0', 'no threshold', 0, 100),
        new Coupon('C10', 'ten off', 10000, 1000),
        new Coupon('C20', 'twenty off', 30000, 2000)
      ]);
      let subtotal: Money = new Money(50000);
      expect(book.applicable(subtotal).length).assertEqual(3);
      let best: Coupon | undefined = book.best(subtotal);
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual('C20');
      }
      expect(book.bestDiscount(subtotal).cents()).assertEqual(2000);
      expect(book.payable(subtotal).cents()).assertEqual(48000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0310
     * @tc.name      checkout_boundary_expected_payable_matches_cart_across_boundaries_031
     * @tc.desc      Verify an independent payable calculation agrees across threshold boundaries.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_expected_payable_matches_cart_across_boundaries_031', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_expected_payable_matches_cart_across_boundaries_031');
      let book: CouponBook = defaultCouponBook();
      let boundaries: number[] = [0, 100, 9999, 10000, 29999, 30000, 100000, 500000];
      for (let index: number = 0; index < boundaries.length; index++) {
        let cents: number = boundaries[index];
        let cart: Cart = Cart.fromLines([cartLine(4, cents, 1)]);
        expect(cart.subtotal().cents()).assertEqual(cents);
        expect(cart.payable(book).cents()).assertEqual(expectedPayable(cents, book));
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0320
     * @tc.name      checkout_boundary_order_from_lines_copies_fixtures_032
     * @tc.desc      Verify an order copies its lines so later fixture edits cannot alter order totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_order_from_lines_copies_fixtures_032', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_order_from_lines_copies_fixtures_032');
      let fixture: CartLine[] = [cartLine(4, 8900, 2), cartLine(2, 129900, 1)];
      let order: Order = new Order(1, fixture, OrderState.OBLIGATION, 100);
      expect(order.total().cents()).assertEqual(2 * 8900 + 129900);
      expect(order.quantity()).assertEqual(3);
      fixture[0].quantity = 99;
      fixture.push(cartLine(7, 15900, 1));
      expect(order.total().cents()).assertEqual(2 * 8900 + 129900);
      expect(order.quantity()).assertEqual(3);
      expect(order.lines.length).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0330
     * @tc.name      checkout_boundary_order_advance_full_lifecycle_033
     * @tc.desc      Verify advancing an order walks all four transitions then stops at COMPLETED.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_order_advance_full_lifecycle_033', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_order_advance_full_lifecycle_033');
      let order: Order = new Order(1, [cartLine(4, 8900, 2)], OrderState.OBLIGATION, 10);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_DELIVERY);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_RECEIVE);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_EVALUATE);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.COMPLETED);
      expect(order.isFinal()).assertTrue();
      expect(order.advance()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0340
     * @tc.name      checkout_boundary_order_cancel_allowed_only_in_early_states_034
     * @tc.desc      Verify cancel succeeds only from OBLIGATION and WAIT_DELIVERY.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_order_cancel_allowed_only_in_early_states_034', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_order_cancel_allowed_only_in_early_states_034');
      let early: Order = new Order(1, [cartLine(4, 8900, 1)], OrderState.OBLIGATION, 10);
      expect(early.canCancel()).assertTrue();
      expect(early.cancel()).assertTrue();
      expect(early.state).assertEqual(OrderState.CANCELLED);
      expect(early.isFinal()).assertTrue();
      let delivery: Order = new Order(2, [cartLine(4, 8900, 1)], OrderState.WAIT_DELIVERY, 20);
      expect(delivery.cancel()).assertTrue();
      let received: Order = new Order(3, [cartLine(4, 8900, 1)], OrderState.WAIT_RECEIVE, 30);
      expect(received.canCancel()).assertFalse();
      expect(received.cancel()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0350
     * @tc.name      checkout_boundary_order_refund_allowed_only_in_wait_states_035
     * @tc.desc      Verify refund succeeds only from WAIT_RECEIVE and WAIT_EVALUATE.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_order_refund_allowed_only_in_wait_states_035', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_order_refund_allowed_only_in_wait_states_035');
      let receive: Order = new Order(1, [cartLine(4, 8900, 1)], OrderState.WAIT_RECEIVE, 10);
      expect(receive.canRefund()).assertTrue();
      expect(receive.refund()).assertTrue();
      expect(receive.state).assertEqual(OrderState.REFUND);
      expect(receive.isFinal()).assertTrue();
      let evaluate: Order = new Order(2, [cartLine(4, 8900, 1)], OrderState.WAIT_EVALUATE, 20);
      expect(evaluate.refund()).assertTrue();
      let obligation: Order = new Order(3, [cartLine(4, 8900, 1)], OrderState.OBLIGATION, 30);
      expect(obligation.canRefund()).assertFalse();
      expect(obligation.refund()).assertFalse();
      let completed: Order = new Order(4, [cartLine(4, 8900, 1)], OrderState.COMPLETED, 40);
      expect(completed.refund()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0360
     * @tc.name      checkout_boundary_order_center_counts_exclude_refund_from_spent_036
     * @tc.desc      Verify order counts cover every state while spent ignores cancelled and refunded orders.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_order_center_counts_exclude_refund_from_spent_036', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_order_center_counts_exclude_refund_from_spent_036');
      let orders: Order[] = [
        new Order(1, [cartLine(4, 1000, 1)], OrderState.OBLIGATION, 10),
        new Order(2, [cartLine(4, 2000, 1)], OrderState.COMPLETED, 40),
        new Order(3, [cartLine(4, 3000, 1)], OrderState.CANCELLED, 20),
        new Order(4, [cartLine(4, 4000, 1)], OrderState.REFUND, 30)
      ];
      let center: OrderCenter = new OrderCenter(orders);
      let counts = center.counts();
      expect(center.size()).assertEqual(4);
      expect(counts.total).assertEqual(4);
      expect(counts.obligation).assertEqual(1);
      expect(counts.completed).assertEqual(1);
      expect(counts.cancelled).assertEqual(1);
      expect(counts.refund).assertEqual(1);
      expect(center.spent().cents()).assertEqual(3000);
      let latest: Order | undefined = center.latest();
      expect(latest !== undefined).assertTrue();
      if (latest !== undefined) {
        expect(latest.id).assertEqual(2);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0370
     * @tc.name      checkout_boundary_user_account_add_points_ignores_non_positive_037
     * @tc.desc      Verify adding zero or negative points never reduces the account balance.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_user_account_add_points_ignores_non_positive_037', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_user_account_add_points_ignores_non_positive_037');
      let account: UserAccount = new UserAccount('shopper', 150, 2);
      expect(account.addPoints(0)).assertEqual(150);
      expect(account.addPoints(-500)).assertEqual(150);
      expect(account.points).assertEqual(150);
      expect(account.addPoints(250)).assertEqual(400);
      expect(account.pointsValue().cents()).assertEqual(400);
      expect(account.levelName()).assertEqual('silver');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0380
     * @tc.name      checkout_boundary_user_account_redeem_respects_balance_bounds_038
     * @tc.desc      Verify redeem rejects non-positive or excessive amounts and keeps balance consistent.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_user_account_redeem_respects_balance_bounds_038', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_user_account_redeem_respects_balance_bounds_038');
      let account: UserAccount = new UserAccount('shopper', 300, 1);
      expect(account.redeem(0)).assertFalse();
      expect(account.redeem(-100)).assertFalse();
      expect(account.redeem(301)).assertFalse();
      expect(account.points).assertEqual(300);
      expect(account.redeem(300)).assertTrue();
      expect(account.points).assertEqual(0);
      expect(account.pointsValue().cents()).assertEqual(0);
      expect(account.levelName()).assertEqual('bronze');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0390
     * @tc.name      checkout_boundary_line_at_out_of_range_returns_undefined_039
     * @tc.desc      Verify lineAt returns undefined for negative and oversized indices.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_line_at_out_of_range_returns_undefined_039', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_line_at_out_of_range_returns_undefined_039');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2), cartLine(2, 129900, 1)]);
      expect(cart.lineAt(-1) === undefined).assertTrue();
      expect(cart.lineAt(2) === undefined).assertTrue();
      expect(cart.lineAt(99) === undefined).assertTrue();
      let first: CartLine | undefined = cart.lineAt(0);
      let second: CartLine | undefined = cart.lineAt(1);
      expect(first !== undefined).assertTrue();
      expect(second !== undefined).assertTrue();
      if (first !== undefined && second !== undefined) {
        expect(first.goodsId).assertEqual(4);
        expect(second.goodsId).assertEqual(2);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0400
     * @tc.name      checkout_boundary_index_of_returns_negative_for_missing_goods_040
     * @tc.desc      Verify indexOf reports -1 for absent goods and a valid index otherwise.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_index_of_returns_negative_for_missing_goods_040', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_index_of_returns_negative_for_missing_goods_040');
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2), cartLine(2, 129900, 1)]);
      expect(cart.indexOf(4)).assertEqual(0);
      expect(cart.indexOf(2)).assertEqual(1);
      expect(cart.indexOf(9)).assertEqual(-1);
      expect(cart.contains(9)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0410
     * @tc.name      checkout_boundary_merge_combines_disjoint_lines_and_accumulates_overlap_041
     * @tc.desc      Verify merge copies disjoint lines and sums quantities for shared goods ids.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_merge_combines_disjoint_lines_and_accumulates_overlap_041', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_merge_combines_disjoint_lines_and_accumulates_overlap_041');
      let left: Cart = Cart.fromLines([cartLine(4, 8900, 2), cartLine(2, 129900, 1)]);
      let right: Cart = Cart.fromLines([cartLine(4, 8900, 3), cartLine(7, 15900, 1)]);
      left.merge(right);
      expect(left.distinctCount()).assertEqual(3);
      expect(left.quantityOf(4)).assertEqual(5);
      expect(left.quantityOf(2)).assertEqual(1);
      expect(left.quantityOf(7)).assertEqual(1);
      expect(left.subtotal().cents()).assertEqual(5 * 8900 + 129900 + 15900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0420
     * @tc.name      checkout_boundary_merge_clamps_overlapping_quantity_to_cap_042
     * @tc.desc      Verify merge never pushes an overlapping line past the per-line maximum.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_merge_clamps_overlapping_quantity_to_cap_042', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_merge_clamps_overlapping_quantity_to_cap_042');
      let left: Cart = Cart.fromLines([cartLine(4, 8900, 60)]);
      let right: Cart = Cart.fromLines([cartLine(4, 8900, 80)]);
      left.merge(right);
      expect(left.quantityOf(4)).assertEqual(MAX_CART_QUANTITY);
      expect(left.subtotal().cents()).assertEqual(MAX_CART_QUANTITY * 8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0430
     * @tc.name      checkout_boundary_coupon_zero_threshold_always_applicable_043
     * @tc.desc      Verify a zero-threshold coupon applies even to an empty subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_coupon_zero_threshold_always_applicable_043', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_coupon_zero_threshold_always_applicable_043');
      let book: CouponBook = new CouponBook([new Coupon('C0', 'no threshold', 0, 100)]);
      let zero: Money = Money.zero();
      expect(book.applicable(zero).length).assertEqual(1);
      expect(book.bestDiscount(zero).cents()).assertEqual(100);
      expect(book.payable(zero).cents()).assertEqual(0);
      expect(book.payable(new Money(500)).cents()).assertEqual(400);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0440
     * @tc.name      checkout_boundary_payable_equals_subtotal_minus_best_discount_044
     * @tc.desc      Verify payable always equals subtotal minus the independent best discount.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_boundary_payable_equals_subtotal_minus_best_discount_044', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_payable_equals_subtotal_minus_best_discount_044');
      let book: CouponBook = defaultCouponBook();
      let carts: Cart[] = [
        Cart.fromLines([cartLine(4, 8900, 1)]),
        Cart.fromLines([cartLine(4, 8900, 20)]),
        Cart.fromLines([cartLine(0, 499900, 1), cartLine(4, 8900, 3)])
      ];
      for (let index: number = 0; index < carts.length; index++) {
        let subtotal: number = carts[index].subtotal().cents();
        let discount: number = book.bestDiscount(carts[index].subtotal()).cents();
        expect(carts[index].payable(book).cents()).assertEqual(subtotal - discount);
        expect(carts[index].payable(book).cents()).assertEqual(expectedPayable(subtotal, book));
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_BOUNDARY_0450
     * @tc.name      checkout_boundary_order_state_label_matches_every_state_045
     * @tc.desc      Verify every order state maps to its stable label.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_boundary_order_state_label_matches_every_state_045', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_boundary_order_state_label_matches_every_state_045');
      let states: OrderState[] = [
        OrderState.OBLIGATION, OrderState.WAIT_DELIVERY, OrderState.WAIT_RECEIVE,
        OrderState.WAIT_EVALUATE, OrderState.REFUND, OrderState.COMPLETED, OrderState.CANCELLED
      ];
      let labels: string[] = [
        'obligation', 'wait_delivery', 'wait_receive',
        'wait_evaluate', 'refund', 'completed', 'cancelled'
      ];
      for (let index: number = 0; index < states.length; index++) {
        let order: Order = new Order(index + 1, [cartLine(4, 8900, 1)], states[index], index * 10);
        expect(order.stateLabel()).assertEqual(labels[index]);
      }
    });
  });
}
