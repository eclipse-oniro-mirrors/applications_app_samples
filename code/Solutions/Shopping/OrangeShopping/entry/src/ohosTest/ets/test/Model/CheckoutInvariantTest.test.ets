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

import { describe, beforeAll, it, afterEach, expect } from '@ohos/hypium';
import { yieldToEventLoop } from '../Shared/TestDriver';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  Address,
  AddressBook,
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
import { throwsSync } from '../Shared/AsyncSupport';
import {
  COUPONS,
  INVALID_PHONES,
  PHONE_SAMPLES,
  cartLine,
  createAddress,
  defaultCatalog,
  defaultCouponBook,
  emptyCouponBook,
  orderLines
} from '../Shared/TestData';

const DOMAIN: number = 0x0000;
const TAG: string = 'OrangeShoppingTest';

const MAX_CART_QUANTITY: number = 99;
const POINTS_PER_YUAN: number = 100;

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

/** Builds an order straight from the selected lines, like checkout does. */
function checkout(id: number, cart: Cart): Order {
  let selected: CartLine[] = cart.selectedLines();
  let copies: CartLine[] = [];
  for (let index: number = 0; index < selected.length; index++) {
    copies.push(selected[index].copy());
  }
  return new Order(id, copies, OrderState.OBLIGATION, id * 1000);
}

/** Counts how many addresses currently carry the default flag. */
function defaultCount(book: AddressBook): number {
  let count: number = 0;
  let all: Address[] = book.all();
  for (let index: number = 0; index < all.length; index++) {
    if (all[index].isDefault) {
      count++;
    }
  }
  return count;
}

export default function checkoutInvariantTest() {
  describe('OrangeShoppingCheckoutInvariant', () => {
    beforeAll(() => {
      hilog.info(DOMAIN, TAG, '%{public}s', 'checkout invariant suite prepared');
    });

    afterEach(async () => {
      await yieldToEventLoop();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0010
     * @tc.name      checkout_invariant_payable_never_negative_with_oversized_coupon_001
     * @tc.desc      Verify payable stays zero when the coupon discount exceeds the subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_payable_never_negative_with_oversized_coupon_001', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_payable_never_negative_with_oversized_coupon_001');
      let book: CouponBook = new CouponBook([new Coupon('BIG', 'oversized', 0, 500000)]);
      let cart: Cart = Cart.fromLines([cartLine(4, 8900, 2)]);
      expect(cart.subtotal().cents()).assertEqual(17800);
      let payable: Money = cart.payable(book);
      expect(payable.cents()).assertEqual(0);
      expect(payable.isNegative()).assertFalse();
      expect(payable.equals(Money.zero())).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0020
     * @tc.name      checkout_invariant_payable_equals_subtotal_minus_best_discount_002
     * @tc.desc      Verify payable equals subtotal minus best discount for every fixture cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_payable_equals_subtotal_minus_best_discount_002', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_payable_equals_subtotal_minus_best_discount_002');
      let book: CouponBook = defaultCouponBook();
      let prices: number[] = [499900, 129900, 59900, 29900, 8900];
      for (let index: number = 0; index < prices.length; index++) {
        let cart: Cart = Cart.fromLines([cartLine(index, prices[index], index + 1)]);
        let subtotal: number = cart.subtotal().cents();
        expect(subtotal).assertEqual(prices[index] * (index + 1));
        expect(cart.payable(book).cents()).assertEqual(expectedPayable(subtotal, book));
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0030
     * @tc.name      checkout_invariant_without_coupons_payable_equals_subtotal_003
     * @tc.desc      Verify an empty coupon book leaves payable identical to the subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_without_coupons_payable_equals_subtotal_003', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_without_coupons_payable_equals_subtotal_003');
      let book: CouponBook = emptyCouponBook();
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1),
        cartLine(4, 8900, 3, false),
        cartLine(5, 29900, 2)
      ]);
      let subtotal: number = cart.subtotal().cents();
      expect(subtotal).assertEqual(499900 + 29900 * 2);
      expect(cart.totalWithCoupon(book).cents()).assertEqual(0);
      expect(cart.payable(book).cents()).assertEqual(subtotal);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0040
     * @tc.name      checkout_invariant_order_total_matches_selected_cart_subtotal_004
     * @tc.desc      Verify the order created at checkout totals exactly the selected subtotal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_order_total_matches_selected_cart_subtotal_004', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_order_total_matches_selected_cart_subtotal_004');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1, true),
        cartLine(2, 129900, 2, false),
        cartLine(4, 8900, 3, true)
      ]);
      let order: Order = checkout(101, cart);
      expect(order.total().cents()).assertEqual(cart.subtotal().cents());
      expect(order.total().cents()).assertEqual(499900 + 8900 * 3);
      expect(order.quantity()).assertEqual(cart.selectedQuantity());
      expect(order.lines.length).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0050
     * @tc.name      checkout_invariant_order_total_stable_across_state_machine_005
     * @tc.desc      Verify advancing the order state never mutates totals or quantities.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_order_total_stable_across_state_machine_005', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_order_total_stable_across_state_machine_005');
      let order: Order = new Order(202, orderLines(3, 59900, 4), OrderState.OBLIGATION, 1);
      let totalBefore: number = order.total().cents();
      let quantityBefore: number = order.quantity();
      let hops: number = 0;
      while (order.advance()) {
        hops++;
        expect(order.total().cents()).assertEqual(totalBefore);
        expect(order.quantity()).assertEqual(quantityBefore);
      }
      expect(hops).assertEqual(4);
      expect(order.state).assertEqual(OrderState.COMPLETED);
      expect(order.isFinal()).assertTrue();
      expect(order.advance()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0060
     * @tc.name      checkout_invariant_cancel_and_refund_are_exclusive_paths_006
     * @tc.desc      Verify cancel and refund can never both succeed on the same order.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_cancel_and_refund_are_exclusive_paths_006', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_cancel_and_refund_are_exclusive_paths_006');
      let early: Order = new Order(301, orderLines(4, 8900, 1), OrderState.WAIT_DELIVERY, 1);
      expect(early.canCancel()).assertTrue();
      expect(early.canRefund()).assertFalse();
      expect(early.cancel()).assertTrue();
      expect(early.refund()).assertFalse();
      expect(early.state).assertEqual(OrderState.CANCELLED);
      let late: Order = new Order(302, orderLines(4, 8900, 1), OrderState.WAIT_RECEIVE, 2);
      expect(late.canCancel()).assertFalse();
      expect(late.canRefund()).assertTrue();
      expect(late.refund()).assertTrue();
      expect(late.cancel()).assertFalse();
      expect(late.state).assertEqual(OrderState.REFUND);
      expect(late.total().cents()).assertEqual(8900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0070
     * @tc.name      checkout_invariant_merge_with_empty_cart_is_identity_007
     * @tc.desc      Verify merging an empty cart leaves subtotal and lines untouched.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_merge_with_empty_cart_is_identity_007', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_merge_with_empty_cart_is_identity_007');
      let cart: Cart = Cart.fromLines([cartLine(0, 499900, 2), cartLine(5, 29900, 1)]);
      let subtotalBefore: number = cart.subtotal().cents();
      let linesBefore: number = cart.distinctCount();
      cart.merge(new Cart());
      expect(cart.subtotal().cents()).assertEqual(subtotalBefore);
      expect(cart.distinctCount()).assertEqual(linesBefore);
      expect(cart.quantityOf(0)).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0080
     * @tc.name      checkout_invariant_merge_caps_combined_quantity_at_limit_008
     * @tc.desc      Verify merging duplicate lines caps the combined quantity at 99.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_merge_caps_combined_quantity_at_limit_008', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_merge_caps_combined_quantity_at_limit_008');
      let left: Cart = Cart.fromLines([cartLine(4, 8900, 60)]);
      let right: Cart = Cart.fromLines([cartLine(4, 8900, 60), cartLine(7, 15900, 5)]);
      left.merge(right);
      expect(left.distinctCount()).assertEqual(2);
      expect(left.quantityOf(4)).assertEqual(MAX_CART_QUANTITY);
      expect(left.quantityOf(7)).assertEqual(5);
      expect(left.subtotal().cents()).assertEqual(8900 * MAX_CART_QUANTITY + 15900 * 5);
      expect(left.subtotal().cents()).assertEqual(rawLineSum(left.allLines(), true));
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0090
     * @tc.name      checkout_invariant_snapshot_restore_is_deep_and_stable_009
     * @tc.desc      Verify restoring a snapshot is immune to later mutations of the source cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_snapshot_restore_is_deep_and_stable_009', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_snapshot_restore_is_deep_and_stable_009');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1, true),
        cartLine(2, 129900, 2, false)
      ]);
      let snapshotSubtotal: number = cart.subtotal().cents();
      let restored: Cart = Cart.restore(cart.snapshot());
      cart.setQuantity(0, 3);
      cart.setSelected(2, true);
      cart.add(4, 8900, 1);
      expect(restored.subtotal().cents()).assertEqual(snapshotSubtotal);
      expect(restored.distinctCount()).assertEqual(2);
      expect(restored.quantityOf(0)).assertEqual(1);
      expect(restored.contains(4)).assertFalse();
      expect(cart.subtotal().cents()).assertEqual(499900 * 3 + 129900 * 2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0100
     * @tc.name      checkout_invariant_applicable_coupons_grow_monotonically_010
     * @tc.desc      Verify a larger subtotal can only unlock more coupons, never fewer.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_applicable_coupons_grow_monotonically_010', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_applicable_coupons_grow_monotonically_010');
      let book: CouponBook = defaultCouponBook();
      let ladder: number[] = [0, 5000, 10000, 30000, 100000, 500000];
      let previousCount: number = 0;
      for (let index: number = 0; index < ladder.length; index++) {
        let applicable: Coupon[] = book.applicable(new Money(ladder[index]));
        expect(applicable.length >= previousCount).assertTrue();
        previousCount = applicable.length;
      }
      expect(book.applicable(new Money(0)).length).assertEqual(1);
      expect(book.applicable(new Money(500000)).length).assertEqual(COUPONS.length);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0110
     * @tc.name      checkout_invariant_best_discount_is_maximum_of_applicable_011
     * @tc.desc      Verify bestDiscount always equals the maximum applicable coupon value.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_best_discount_is_maximum_of_applicable_011', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_best_discount_is_maximum_of_applicable_011');
      let book: CouponBook = defaultCouponBook();
      let samples: number[] = [100, 10000, 30001, 99999, 100000, 499900];
      for (let index: number = 0; index < samples.length; index++) {
        let subtotal: Money = new Money(samples[index]);
        let applicable: Coupon[] = book.applicable(subtotal);
        let maxDiscount: number = 0;
        for (let couponIndex: number = 0; couponIndex < applicable.length; couponIndex++) {
          if (applicable[couponIndex].discountCents > maxDiscount) {
            maxDiscount = applicable[couponIndex].discountCents;
          }
        }
        expect(book.bestDiscount(subtotal).cents()).assertEqual(maxDiscount);
        expect(book.payable(subtotal).cents()).assertEqual(expectedPayable(samples[index], book));
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0120
     * @tc.name      checkout_invariant_deselect_keeps_subtotal_and_quantity_aligned_012
     * @tc.desc      Verify deselecting a line lowers subtotal and selected quantity together.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_deselect_keeps_subtotal_and_quantity_aligned_012', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_deselect_keeps_subtotal_and_quantity_aligned_012');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1),
        cartLine(2, 129900, 2),
        cartLine(4, 8900, 3)
      ]);
      expect(cart.selectedQuantity()).assertEqual(6);
      expect(cart.isAllSelected()).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(cart.allLinesSubtotal().cents());
      cart.setSelected(2, false);
      expect(cart.selectedQuantity()).assertEqual(4);
      expect(cart.isAllSelected()).assertFalse();
      expect(cart.subtotal().cents()).assertEqual(499900 + 8900 * 3);
      expect(cart.subtotal().cents()).assertEqual(rawLineSum(cart.selectedLines(), false));
      cart.setAllSelected(true);
      expect(cart.subtotal().cents()).assertEqual(cart.allLinesSubtotal().cents());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0130
     * @tc.name      checkout_invariant_stock_clamp_preserves_line_sum_identity_013
     * @tc.desc      Verify clamping to stock keeps subtotal equal to the raw sum of lines.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_stock_clamp_preserves_line_sum_identity_013', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_stock_clamp_preserves_line_sum_identity_013');
      let cart: Cart = new Cart();
      let clamped: number = cart.add(5, 29900, 500, 25);
      expect(clamped).assertEqual(25);
      expect(cart.subtotal().cents()).assertEqual(rawLineSum(cart.allLines(), true));
      let raised: number = cart.setQuantity(5, 400, 999);
      expect(raised).assertEqual(MAX_CART_QUANTITY);
      expect(cart.subtotal().cents()).assertEqual(29900 * MAX_CART_QUANTITY);
      cart.increase(5, 50);
      expect(cart.quantityOf(5)).assertEqual(MAX_CART_QUANTITY);
      expect(cart.subtotal().cents()).assertEqual(rawLineSum(cart.allLines(), true));
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0140
     * @tc.name      checkout_invariant_order_counts_partition_the_center_014
     * @tc.desc      Verify state counts sum to total and spent skips cancelled and refund orders.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_order_counts_partition_the_center_014', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_order_counts_partition_the_center_014');
      let orders: Order[] = [
        new Order(1, orderLines(0, 499900, 1), OrderState.OBLIGATION, 10),
        new Order(2, orderLines(2, 129900, 2), OrderState.WAIT_DELIVERY, 20),
        new Order(3, orderLines(4, 8900, 3), OrderState.CANCELLED, 30),
        new Order(4, orderLines(5, 29900, 1), OrderState.REFUND, 40),
        new Order(5, orderLines(7, 15900, 2), OrderState.COMPLETED, 50)
      ];
      let center: OrderCenter = new OrderCenter(orders);
      let counts = center.counts();
      expect(counts.total).assertEqual(5);
      let partition: number = counts.obligation + counts.waitDelivery + counts.waitReceive +
        counts.waitEvaluate + counts.refund + counts.completed + counts.cancelled;
      expect(partition).assertEqual(counts.total);
      expect(counts.cancelled).assertEqual(1);
      expect(counts.refund).assertEqual(1);
      let spent: number = 499900 + 129900 * 2 + 15900 * 2;
      expect(center.spent().cents()).assertEqual(spent);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0150
     * @tc.name      checkout_invariant_latest_order_matches_descending_sort_head_015
     * @tc.desc      Verify latest() always equals the head of the descending creation sort.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_latest_order_matches_descending_sort_head_015', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_latest_order_matches_descending_sort_head_015');
      let orders: Order[] = [
        new Order(1, orderLines(4, 8900, 1), OrderState.COMPLETED, 300),
        new Order(2, orderLines(4, 8900, 1), OrderState.COMPLETED, 100),
        new Order(3, orderLines(4, 8900, 1), OrderState.COMPLETED, 500),
        new Order(4, orderLines(4, 8900, 1), OrderState.COMPLETED, 200)
      ];
      let center: OrderCenter = new OrderCenter(orders);
      let latest: Order | undefined = center.latest();
      let sorted: Order[] = center.sortedByCreatedAt(true);
      expect(latest !== undefined).assertTrue();
      if (latest !== undefined) {
        expect(latest.id).assertEqual(3);
        expect(sorted[0].id).assertEqual(latest.id);
      }
      for (let index: number = 1; index < sorted.length; index++) {
        expect(sorted[index - 1].createdAt >= sorted[index].createdAt).assertTrue();
      }
      let ascending: Order[] = center.sortedByCreatedAt(false);
      expect(ascending[0].id).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0160
     * @tc.name      checkout_invariant_address_book_keeps_single_default_016
     * @tc.desc      Verify exactly one default address survives every mutation sequence.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_address_book_keeps_single_default_016', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_address_book_keeps_single_default_016');
      let book: AddressBook = new AddressBook();
      let alice: number = book.add(createAddress(0, 'Alice', '18800001765',
        'Anhui', 'Anqing', 'Downtown', '100 Main Road'));
      expect(defaultCount(book)).assertEqual(1);
      let bob: number = book.add(createAddress(0, 'Bob', '13900001234',
        'Beijing', 'Beijing', 'Chaoyang', '200 East Road', true));
      expect(defaultCount(book)).assertEqual(1);
      let defaultAddress: Address | undefined = book.defaultAddress();
      expect(defaultAddress !== undefined).assertTrue();
      if (defaultAddress !== undefined) {
        expect(defaultAddress.id).assertEqual(bob);
      }
      book.setDefault(alice);
      expect(defaultCount(book)).assertEqual(1);
      book.remove(alice);
      expect(defaultCount(book)).assertEqual(1);
      book.remove(bob);
      expect(book.size()).assertEqual(0);
      expect(defaultCount(book)).assertEqual(0);
      expect(book.defaultAddress() === undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0170
     * @tc.name      checkout_invariant_points_balance_survives_redeem_cycle_017
     * @tc.desc      Verify redeem and addPoints keep the balance and point value consistent.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_points_balance_survives_redeem_cycle_017', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_points_balance_survives_redeem_cycle_017');
      let account: UserAccount = new UserAccount('shopper', 0, 3);
      expect(account.addPoints(0)).assertEqual(0);
      expect(account.addPoints(-50)).assertEqual(0);
      expect(account.addPoints(250)).assertEqual(250);
      expect(account.pointsValue().cents())
        .assertEqual(Math.floor(250 / POINTS_PER_YUAN) * 100);
      expect(account.redeem(251)).assertFalse();
      expect(account.redeem(0)).assertFalse();
      expect(account.points).assertEqual(250);
      expect(account.redeem(150)).assertTrue();
      expect(account.points).assertEqual(100);
      expect(account.pointsValue().cents()).assertEqual(100);
      expect(account.levelName()).assertEqual('gold');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0180
     * @tc.name      checkout_invariant_payable_plus_discount_equals_subtotal_018
     * @tc.desc      Verify payable plus discount reconstructs the subtotal whenever affordable.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_payable_plus_discount_equals_subtotal_018', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_payable_plus_discount_equals_subtotal_018');
      let book: CouponBook = defaultCouponBook();
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1),
        cartLine(4, 8900, 2),
        cartLine(7, 15900, 1, false)
      ]);
      let subtotal: number = cart.subtotal().cents();
      let discount: number = cart.totalWithCoupon(book).cents();
      let payable: number = cart.payable(book).cents();
      expect(subtotal).assertEqual(499900 + 8900 * 2);
      expect(discount <= subtotal).assertTrue();
      expect(payable + discount).assertEqual(subtotal);
      expect(payable).assertEqual(expectedPayable(subtotal, book));
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0190
     * @tc.name      checkout_invariant_full_pipeline_totals_stay_consistent_019
     * @tc.desc      Verify browse, add, adjust, coupon, order and points stages keep totals aligned.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_full_pipeline_totals_stay_consistent_019', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_full_pipeline_totals_stay_consistent_019');
      let catalog = defaultCatalog();
      let watch = catalog.byId(2);
      let tea = catalog.byId(4);
      expect(watch !== undefined && tea !== undefined).assertTrue();
      if (watch === undefined || tea === undefined) {
        return;
      }
      let cart: Cart = new Cart();
      cart.add(watch.id, watch.price.cents(), 1, watch.stock);
      cart.add(tea.id, tea.price.cents(), 5, tea.stock);
      expect(cart.subtotal().cents()).assertEqual(129900 + 8900 * 5);
      cart.decrease(tea.id, 2);
      expect(cart.subtotal().cents()).assertEqual(129900 + 8900 * 3);
      let book: CouponBook = defaultCouponBook();
      let payable: number = cart.payable(book).cents();
      expect(payable).assertEqual(expectedPayable(cart.subtotal().cents(), book));
      let order: Order = checkout(900, cart);
      expect(order.total().cents()).assertEqual(cart.subtotal().cents());
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_DELIVERY);
      let account: UserAccount = new UserAccount('shopper', 0, 1);
      account.addPoints(Math.floor(payable / 100));
      expect(account.points).assertEqual(Math.floor(payable / 100));
      expect(order.total().cents()).assertEqual(rawLineSum(order.lines, false));
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0200
     * @tc.name      checkout_invariant_clear_then_restore_rebuilds_identical_totals_020
     * @tc.desc      Verify clearing the cart and restoring the snapshot rebuilds the same totals.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_clear_then_restore_rebuilds_identical_totals_020', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_clear_then_restore_rebuilds_identical_totals_020');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1, true),
        cartLine(2, 129900, 2, false),
        cartLine(5, 29900, 4, true)
      ]);
      let snapshot = cart.snapshot();
      let subtotalBefore: number = cart.subtotal().cents();
      let quantityBefore: number = cart.totalQuantity();
      cart.clear();
      expect(cart.isEmpty()).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(0);
      let restored: Cart = Cart.restore(snapshot);
      expect(restored.subtotal().cents()).assertEqual(subtotalBefore);
      expect(restored.totalQuantity()).assertEqual(quantityBefore);
      expect(restored.distinctCount()).assertEqual(3);
      expect(restored.selectedQuantity()).assertEqual(1 + 4);
      expect(restored.allLinesSubtotal().cents())
        .assertEqual(499900 + 129900 * 2 + 29900 * 4);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0210
     * @tc.name      checkout_invariant_money_add_subtract_roundtrip_is_lossless_021
     * @tc.desc      Verify adding then subtracting the same amount restores the original money.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_money_add_subtract_roundtrip_is_lossless_021', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_money_add_subtract_roundtrip_is_lossless_021');
      let base: Money = new Money(499900);
      let delta: Money = new Money(8900);
      expect(base.add(delta).subtract(delta).equals(base)).assertTrue();
      expect(base.add(delta).cents()).assertEqual(508800);
      expect(delta.multiply(3).cents()).assertEqual(26700);
      expect(Money.sum([base, delta, delta]).cents()).assertEqual(517700);
      expect(base.compareTo(base)).assertEqual(0);
      expect(base.compareTo(delta)).assertEqual(1);
      expect(delta.compareTo(base)).assertEqual(-1);
      expect(base.equals(new Money(499900))).assertTrue();
      expect(base.equals(delta)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0220
     * @tc.name      checkout_invariant_money_percentage_bounds_and_rejection_022
     * @tc.desc      Verify percentage endpoints round correctly and reject out of range input.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_money_percentage_bounds_and_rejection_022', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_money_percentage_bounds_and_rejection_022');
      let amount: Money = new Money(1005);
      expect(amount.percentage(0).cents()).assertEqual(0);
      expect(amount.percentage(100).cents()).assertEqual(1005);
      expect(amount.percentage(15).cents()).assertEqual(151);
      expect(amount.percentage(50).cents()).assertEqual(503);
      expect(throwsSync(() => {
        amount.percentage(-1);
      })).assertTrue();
      expect(throwsSync(() => {
        amount.percentage(101);
      })).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0230
     * @tc.name      checkout_invariant_money_rejects_negative_multiply_and_non_finite_023
     * @tc.desc      Verify multiply rejects negative quantity and constructor rejects non finite cents.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_money_rejects_negative_multiply_and_non_finite_023', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_money_rejects_negative_multiply_and_non_finite_023');
      let amount: Money = new Money(100);
      expect(throwsSync(() => {
        amount.multiply(-1);
      })).assertTrue();
      expect(amount.multiply(0).isZero()).assertTrue();
      expect(throwsSync(() => {
        new Money(Number.NaN);
      })).assertTrue();
      expect(throwsSync(() => {
        new Money(Number.POSITIVE_INFINITY);
      })).assertTrue();
      let negative: Money = new Money(100).subtract(new Money(250));
      expect(negative.isNegative()).assertTrue();
      expect(negative.clampAtZero().cents()).assertEqual(0);
      expect(amount.clampAtZero().equals(amount)).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0240
     * @tc.name      checkout_invariant_money_format_pads_cents_and_signs_negatives_024
     * @tc.desc      Verify formatting pads single digit cents and prefixes the negative sign.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_money_format_pads_cents_and_signs_negatives_024', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_money_format_pads_cents_and_signs_negatives_024');
      expect(Money.zero().format()).assertEqual('¥0.00');
      expect(new Money(5).format()).assertEqual('¥0.05');
      expect(new Money(1205).format()).assertEqual('¥12.05');
      expect(new Money(499900).format()).assertEqual('¥4999.00');
      expect(new Money(-5).format()).assertEqual('-¥0.05');
      expect(new Money(-1205).format()).assertEqual('-¥12.05');
      expect(Money.ofYuan(12.34).format()).assertEqual('¥12.34');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0250
     * @tc.name      checkout_invariant_coupon_apply_never_produces_negative_025
     * @tc.desc      Verify applying a coupon floors the result at zero cents.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_coupon_apply_never_produces_negative_025', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_coupon_apply_never_produces_negative_025');
      let coupon: Coupon = new Coupon('HALF', 'half off', 0, 5000);
      expect(coupon.apply(new Money(20000)).cents()).assertEqual(15000);
      expect(coupon.apply(new Money(5000)).cents()).assertEqual(0);
      expect(coupon.apply(new Money(4999)).cents()).assertEqual(0);
      expect(coupon.apply(Money.zero()).cents()).assertEqual(0);
      expect(coupon.isUsableFor(0)).assertTrue();
      let gated: Coupon = new Coupon('GATED', 'needs threshold', 30000, 2000);
      expect(gated.isUsableFor(29999)).assertFalse();
      expect(gated.isUsableFor(30000)).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0260
     * @tc.name      checkout_invariant_best_coupon_tie_prefers_first_applicable_026
     * @tc.desc      Verify equal discounts resolve deterministically to the first applicable coupon.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_best_coupon_tie_prefers_first_applicable_026', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_best_coupon_tie_prefers_first_applicable_026');
      let first: Coupon = new Coupon('A', 'first tie', 0, 500);
      let second: Coupon = new Coupon('B', 'second tie', 1000, 500);
      let book: CouponBook = new CouponBook([first, second]);
      let subtotal: Money = new Money(2000);
      expect(book.applicable(subtotal).length).assertEqual(2);
      let best: Coupon | undefined = book.best(subtotal);
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual('A');
      }
      expect(book.bestDiscount(subtotal).cents()).assertEqual(500);
      expect(book.payable(subtotal).cents()).assertEqual(1500);
      expect(book.best(new Money(999))?.id).assertEqual('A');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0270
     * @tc.name      checkout_invariant_non_positive_add_leaves_cart_untouched_027
     * @tc.desc      Verify adding zero, negative quantity or zero stock never mutates the cart.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_non_positive_add_leaves_cart_untouched_027', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_non_positive_add_leaves_cart_untouched_027');
      let cart: Cart = Cart.fromLines([cartLine(0, 499900, 2)]);
      let subtotalBefore: number = cart.subtotal().cents();
      expect(cart.add(0, 499900, 0)).assertEqual(2);
      expect(cart.add(0, 499900, -3)).assertEqual(2);
      expect(cart.add(9, 8900, 1, 0)).assertEqual(0);
      expect(cart.contains(9)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(subtotalBefore);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0280
     * @tc.name      checkout_invariant_non_positive_set_quantity_removes_line_028
     * @tc.desc      Verify setting quantity to zero or below deletes the line and returns zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_non_positive_set_quantity_removes_line_028', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_non_positive_set_quantity_removes_line_028');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1),
        cartLine(4, 8900, 3)
      ]);
      expect(cart.setQuantity(4, 0)).assertEqual(0);
      expect(cart.contains(4)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(499900);
      expect(cart.setQuantity(4, 2)).assertEqual(0);
      expect(cart.setQuantity(0, -1)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(rawLineSum(cart.allLines(), true));
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0290
     * @tc.name      checkout_invariant_missing_line_adjustments_return_zero_029
     * @tc.desc      Verify increase and decrease on absent goods return zero without side effects.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_missing_line_adjustments_return_zero_029', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_missing_line_adjustments_return_zero_029');
      let cart: Cart = Cart.fromLines([cartLine(2, 129900, 2)]);
      expect(cart.increase(99)).assertEqual(0);
      expect(cart.decrease(99)).assertEqual(0);
      expect(cart.quantityOf(99)).assertEqual(0);
      expect(cart.remove(99)).assertFalse();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(259800);
      expect(cart.increase(2, 3)).assertEqual(5);
      expect(cart.decrease(2, 1)).assertEqual(4);
      expect(cart.subtotal().cents()).assertEqual(129900 * 4);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0300
     * @tc.name      checkout_invariant_toggle_selection_is_an_involution_030
     * @tc.desc      Verify toggling selection twice restores subtotal and selection state exactly.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_toggle_selection_is_an_involution_030', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_toggle_selection_is_an_involution_030');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1),
        cartLine(5, 29900, 2)
      ]);
      let subtotalBefore: number = cart.subtotal().cents();
      expect(cart.toggleSelected(0)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(59800);
      expect(cart.isAllSelected()).assertFalse();
      expect(cart.toggleSelected(0)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(subtotalBefore);
      expect(cart.isAllSelected()).assertTrue();
      expect(cart.toggleSelected(77)).assertFalse();
      expect(cart.subtotal().cents()).assertEqual(subtotalBefore);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0310
     * @tc.name      checkout_invariant_remove_keeps_subtotal_identity_031
     * @tc.desc      Verify every removal keeps subtotal equal to the raw sum of remaining lines.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_remove_keeps_subtotal_identity_031', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_remove_keeps_subtotal_identity_031');
      let cart: Cart = Cart.fromLines([
        cartLine(0, 499900, 1),
        cartLine(2, 129900, 2),
        cartLine(4, 8900, 3),
        cartLine(7, 15900, 1, false)
      ]);
      expect(cart.remove(2)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(rawLineSum(cart.allLines(), true));
      expect(cart.remove(7)).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(rawLineSum(cart.allLines(), true));
      expect(cart.remove(0)).assertTrue();
      expect(cart.distinctCount()).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(8900 * 3);
      expect(cart.remove(0)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0320
     * @tc.name      checkout_invariant_merge_preserves_existing_selection_flag_032
     * @tc.desc      Verify merging quantities never flips the selection of an existing line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_merge_preserves_existing_selection_flag_032', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_merge_preserves_existing_selection_flag_032');
      let left: Cart = Cart.fromLines([cartLine(4, 8900, 2, true)]);
      let right: Cart = Cart.fromLines([cartLine(4, 8900, 3, false)]);
      left.merge(right);
      let line: CartLine | undefined = left.lineAt(0);
      expect(line !== undefined).assertTrue();
      if (line !== undefined) {
        expect(line.selected).assertTrue();
        expect(line.quantity).assertEqual(5);
      }
      expect(left.subtotal().cents()).assertEqual(8900 * 5);
      expect(right.quantityOf(4)).assertEqual(3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0330
     * @tc.name      checkout_invariant_cart_line_copy_is_independent_033
     * @tc.desc      Verify a copied line can be mutated without affecting its source.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_cart_line_copy_is_independent_033', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_cart_line_copy_is_independent_033');
      let source: CartLine = cartLine(0, 499900, 2, true);
      let copy: CartLine = source.copy();
      copy.quantity = 9;
      copy.selected = false;
      copy.unitPriceCents = 100;
      expect(source.quantity).assertEqual(2);
      expect(source.selected).assertTrue();
      expect(source.unitPriceCents).assertEqual(499900);
      expect(source.lineTotal().cents()).assertEqual(999800);
      expect(copy.lineTotal().cents()).assertEqual(900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0340
     * @tc.name      checkout_invariant_state_label_covers_every_order_state_034
     * @tc.desc      Verify each order state maps to its distinct stable label.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_state_label_covers_every_order_state_034', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_state_label_covers_every_order_state_034');
      let states: OrderState[] = [
        OrderState.OBLIGATION, OrderState.WAIT_DELIVERY, OrderState.WAIT_RECEIVE,
        OrderState.WAIT_EVALUATE, OrderState.REFUND, OrderState.COMPLETED,
        OrderState.CANCELLED
      ];
      let labels: string[] = [
        'obligation', 'wait_delivery', 'wait_receive', 'wait_evaluate',
        'refund', 'completed', 'cancelled'
      ];
      for (let index: number = 0; index < states.length; index++) {
        let order: Order = new Order(index, orderLines(4, 8900, 1), states[index], index);
        expect(order.stateLabel()).assertEqual(labels[index]);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0350
     * @tc.name      checkout_invariant_by_state_filter_partitions_order_center_035
     * @tc.desc      Verify per-state filters partition the center and agree with counts.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_by_state_filter_partitions_order_center_035', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_by_state_filter_partitions_order_center_035');
      let orders: Order[] = [];
      let states: OrderState[] = [
        OrderState.OBLIGATION, OrderState.WAIT_DELIVERY, OrderState.WAIT_RECEIVE,
        OrderState.WAIT_EVALUATE, OrderState.REFUND, OrderState.COMPLETED,
        OrderState.CANCELLED
      ];
      for (let round: number = 0; round < 3; round++) {
        for (let index: number = 0; index < states.length; index++) {
          orders.push(new Order(orders.length, orderLines(4, 8900, 1), states[index], orders.length));
        }
      }
      let center: OrderCenter = new OrderCenter(orders);
      let partition: number = 0;
      for (let index: number = 0; index < states.length; index++) {
        let filtered: Order[] = center.byState(states[index]);
        expect(filtered.length).assertEqual(3);
        partition += filtered.length;
      }
      expect(partition).assertEqual(center.size());
      expect(center.counts().total).assertEqual(21);
      expect(center.byState(OrderState.COMPLETED).length).assertEqual(3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0360
     * @tc.name      checkout_invariant_address_update_preserves_single_default_036
     * @tc.desc      Verify updating addresses keeps exactly one default at every step.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_address_update_preserves_single_default_036', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_address_update_preserves_single_default_036');
      let book: AddressBook = new AddressBook();
      let alice: number = book.add(createAddress(0, 'Alice', '18800001765',
        'Anhui', 'Anqing', 'Downtown', '100 Main Road'));
      let bob: number = book.add(createAddress(0, 'Bob', '13900001234',
        'Beijing', 'Beijing', 'Chaoyang', '200 East Road'));
      expect(defaultCount(book)).assertEqual(1);
      let promoted: Address = createAddress(0, 'Bob', '13900001234',
        'Beijing', 'Beijing', 'Haidian', '900 North Road', true);
      expect(book.update(bob, promoted)).assertTrue();
      expect(defaultCount(book)).assertEqual(1);
      let current: Address | undefined = book.defaultAddress();
      expect(current !== undefined).assertTrue();
      if (current !== undefined) {
        expect(current.id).assertEqual(bob);
        expect(current.district).assertEqual('Haidian');
        expect(current.fullAddress()).assertEqual('BeijingBeijingHaidian900 North Road');
      }
      expect(book.update(999, promoted)).assertFalse();
      expect(defaultCount(book)).assertEqual(1);
      expect(book.indexOf(alice) >= 0).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0370
     * @tc.name      checkout_invariant_address_validation_reports_first_fault_037
     * @tc.desc      Verify validation returns error codes in name, phone, city, detail order.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_address_validation_reports_first_fault_037', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_address_validation_reports_first_fault_037');
      let book: AddressBook = new AddressBook();
      let blank: Address = createAddress(0, '  ', '18800001765',
        'Anhui', 'Anqing', 'Downtown', '100 Main Road');
      expect(book.validate(blank)).assertEqual('NAME_EMPTY');
      let badPhone: Address = createAddress(0, 'Alice', '28800001765',
        'Anhui', 'Anqing', 'Downtown', '100 Main Road');
      expect(book.validate(badPhone)).assertEqual('PHONE_INVALID');
      let noCity: Address = createAddress(0, 'Alice', '18800001765',
        '', 'Anqing', 'Downtown', '100 Main Road');
      expect(book.validate(noCity)).assertEqual('CITY_EMPTY');
      let noDetail: Address = createAddress(0, 'Alice', '18800001765',
        'Anhui', 'Anqing', 'Downtown', '   ');
      expect(book.validate(noDetail)).assertEqual('DETAIL_EMPTY');
      let valid: Address = createAddress(0, 'Alice', '18800001765',
        'Anhui', 'Anqing', 'Downtown', '100 Main Road');
      expect(book.validate(valid)).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0380
     * @tc.name      checkout_invariant_phone_classifier_accepts_only_valid_samples_038
     * @tc.desc      Verify every valid phone sample passes and every invalid sample is rejected.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_phone_classifier_accepts_only_valid_samples_038', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_phone_classifier_accepts_only_valid_samples_038');
      for (let index: number = 0; index < PHONE_SAMPLES.length; index++) {
        expect(AddressBook.isValidPhone(PHONE_SAMPLES[index])).assertTrue();
      }
      for (let index: number = 0; index < INVALID_PHONES.length; index++) {
        expect(AddressBook.isValidPhone(INVALID_PHONES[index])).assertFalse();
      }
      expect(PHONE_SAMPLES.length).assertEqual(INVALID_PHONES.length);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0390
     * @tc.name      checkout_invariant_level_name_boundaries_are_exact_039
     * @tc.desc      Verify membership level names switch exactly at levels two, three and five.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL2
     */
    it('checkout_invariant_level_name_boundaries_are_exact_039', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_level_name_boundaries_are_exact_039');
      let names: string[] = ['bronze', 'silver', 'gold', 'diamond'];
      let levels: number[] = [1, 2, 3, 5];
      for (let index: number = 0; index < levels.length; index++) {
        let account: UserAccount = new UserAccount('shopper', 0, levels[index]);
        expect(account.levelName()).assertEqual(names[index]);
      }
      expect(new UserAccount('shopper', 0, 4).levelName()).assertEqual('gold');
      expect(new UserAccount('shopper', 0, 9).levelName()).assertEqual('diamond');
      expect(new UserAccount('shopper', 0, 1).couponCount()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0400
     * @tc.name      checkout_invariant_payable_sweep_reconstructs_every_subtotal_040
     * @tc.desc      Verify payable plus discount rebuilds each swept subtotal or clamps at zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('checkout_invariant_payable_sweep_reconstructs_every_subtotal_040', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_payable_sweep_reconstructs_every_subtotal_040');
      let book: CouponBook = defaultCouponBook();
      let sweep: number[] = [0, 50, 99, 100, 9999, 10000, 30000, 99999, 100000, 499900];
      for (let index: number = 0; index < sweep.length; index++) {
        let subtotal: number = sweep[index];
        let discount: number = book.bestDiscount(new Money(subtotal)).cents();
        let payable: number = book.payable(new Money(subtotal)).cents();
        expect(payable >= 0).assertTrue();
        expect(discount >= 0).assertTrue();
        if (subtotal >= 100) {
          expect(payable + discount).assertEqual(subtotal);
        } else {
          expect(payable).assertEqual(0);
        }
        expect(payable).assertEqual(expectedPayable(subtotal, book));
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CHECKOUT_INVARIANT_0410
     * @tc.name      checkout_invariant_from_lines_isolates_caller_fixtures_041
     * @tc.desc      Verify building a cart copies lines so later fixture edits cannot leak in.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('checkout_invariant_from_lines_isolates_caller_fixtures_041', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: checkout_invariant_from_lines_isolates_caller_fixtures_041');
      let fixture: CartLine[] = [
        cartLine(0, 499900, 1, true),
        cartLine(4, 8900, 2, true)
      ];
      let cart: Cart = Cart.fromLines(fixture);
      let subtotalBefore: number = cart.subtotal().cents();
      fixture[0].quantity = 50;
      fixture[0].selected = false;
      fixture[1].unitPriceCents = 1;
      fixture.push(cartLine(7, 15900, 1));
      expect(cart.distinctCount()).assertEqual(2);
      expect(cart.quantityOf(0)).assertEqual(1);
      expect(cart.subtotal().cents()).assertEqual(subtotalBefore);
      expect(subtotalBefore).assertEqual(499900 + 8900 * 2);
      expect(cart.allLines()[1].unitPriceCents).assertEqual(8900);
    });
  });
}
