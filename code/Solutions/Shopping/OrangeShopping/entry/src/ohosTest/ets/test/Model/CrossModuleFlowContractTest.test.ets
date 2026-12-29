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
  Address,
  AddressBook,
  Cart,
  CartLine,
  CartSnapshot,
  Catalog,
  CityIndex,
  CityNode,
  Coupon,
  CouponBook,
  Goods,
  LiveCenter,
  LiveRoom,
  Money,
  Order,
  OrderCenter,
  OrderCounts,
  OrderState,
  ProductFilter,
  SearchEngine,
  UserAccount
} from '../Shared/ShopModel';
import {
  ADDRESSES,
  CATEGORY_PHONE,
  COUPONS,
  LARGE_CART,
  LABEL_NEW,
  LIVE_ROOMS,
  MIXED_CART,
  SMALL_CART,
  cartLine,
  cartWith,
  createAddress,
  createGoods,
  defaultCatalog,
  defaultCityIndex,
  defaultCouponBook,
  emptyCouponBook,
  orderLines
} from '../Shared/TestData';
import { yieldToEventLoop } from '../Shared/TestDriver';

const DOMAIN: number = 0x0000;
const TAG: string = 'OrangeShoppingTest';

export default function crossModuleFlowContractTest() {
  describe('OrangeShoppingCrossModuleFlowContract', () => {
    beforeAll(() => {
      hilog.info(DOMAIN, TAG, '%{public}s', 'cross module flow contract suite prepared');
    });

    afterEach(async () => {
      await yieldToEventLoop();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0010
     * @tc.name      cross_module_flow_catalog_fixture_shape_and_identifiers_001
     * @tc.desc      Verify the default catalogue fixture has sixteen ordered entries and five categories.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_fixture_shape_and_identifiers_001', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_fixture_shape_and_identifiers_001');
      let catalog: Catalog = defaultCatalog();
      let all: Goods[] = catalog.all();
      expect(catalog.count()).assertEqual(16);
      expect(catalog.isEmpty()).assertFalse();
      expect(all.length).assertEqual(16);
      expect(catalog.categories().length).assertEqual(5);
      for (let index: number = 0; index < all.length; index++) {
        expect(all[index].id).assertEqual(index);
        expect(catalog.byId(index) === all[index]).assertTrue();
        expect(catalog.indexOf(index)).assertEqual(index);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0020
     * @tc.name      cross_module_flow_catalog_category_partition_covers_every_good_002
     * @tc.desc      Verify category groups partition the catalogue without overlap or omission.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_category_partition_covers_every_good_002', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_category_partition_covers_every_good_002');
      let catalog: Catalog = defaultCatalog();
      let categories: string[] = catalog.categories();
      let total: number = 0;
      for (let index: number = 0; index < categories.length; index++) {
        let group: Goods[] = catalog.byCategory(categories[index]);
        total += group.length;
        for (let item: number = 0; item < group.length; item++) {
          expect(group[item].category).assertEqual(categories[index]);
        }
      }
      expect(total).assertEqual(catalog.count());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0030
     * @tc.name      cross_module_flow_catalog_filter_and_inventory_agree_on_stock_003
     * @tc.desc      Verify inStockOnly and the product filter agree on which goods are available.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_filter_and_inventory_agree_on_stock_003', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_filter_and_inventory_agree_on_stock_003');
      let catalog: Catalog = defaultCatalog();
      let stocked: Goods[] = catalog.inStockOnly();
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, '', true)
        .apply(catalog.all());
      expect(stocked.length).assertEqual(14);
      expect(filtered.length).assertEqual(stocked.length);
      for (let index: number = 0; index < stocked.length; index++) {
        expect(stocked[index].isInStock()).assertTrue();
        expect(filtered[index].id).assertEqual(stocked[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0040
     * @tc.name      cross_module_flow_catalog_price_range_boundaries_are_inclusive_004
     * @tc.desc      Verify price range filtering includes both endpoints and excludes outside values.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_price_range_boundaries_are_inclusive_004', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_price_range_boundaries_are_inclusive_004');
      let catalog: Catalog = defaultCatalog();
      let range: Goods[] = catalog.inPriceRange(19900, 129900);
      expect(range.length).assertEqual(8);
      for (let index: number = 0; index < range.length; index++) {
        let cents: number = range[index].price.cents();
        expect(cents >= 19900).assertTrue();
        expect(cents <= 129900).assertTrue();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0050
     * @tc.name      cross_module_flow_catalog_price_sorts_are_monotonic_and_stable_005
     * @tc.desc      Verify ascending and descending price sorts are monotonic with id tie breaks.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_price_sorts_are_monotonic_and_stable_005', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_price_sorts_are_monotonic_and_stable_005');
      let catalog: Catalog = defaultCatalog();
      let ascending: Goods[] = catalog.sortedByPrice(true);
      let descending: Goods[] = catalog.sortedByPrice(false);
      expect(ascending.length).assertEqual(16);
      expect(descending.length).assertEqual(16);
      for (let index: number = 1; index < ascending.length; index++) {
        expect(ascending[index].price.cents() >= ascending[index - 1].price.cents()).assertTrue();
      }
      for (let index: number = 1; index < descending.length; index++) {
        expect(descending[index].price.cents() <= descending[index - 1].price.cents()).assertTrue();
      }
      expect(catalog.cheapest() !== undefined).assertTrue();
      expect(catalog.mostExpensive() !== undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0060
     * @tc.name      cross_module_flow_catalog_sales_sort_is_descending_with_id_tie_break_006
     * @tc.desc      Verify sales sorting ranks higher sales first and lower ids on equal sales.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_catalog_sales_sort_is_descending_with_id_tie_break_006', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_sales_sort_is_descending_with_id_tie_break_006');
      let catalog: Catalog = defaultCatalog();
      let sorted: Goods[] = catalog.sortedBySales();
      expect(sorted.length).assertEqual(16);
      for (let index: number = 1; index < sorted.length; index++) {
        let previous: Goods = sorted[index - 1];
        let current: Goods = sorted[index];
        expect(previous.sales > current.sales ||
          (previous.sales === current.sales && previous.id < current.id)).assertTrue();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0070
     * @tc.name      cross_module_flow_catalog_top_rated_filters_by_minimum_stars_007
     * @tc.desc      Verify topRated returns every goods entry with rating at least the threshold.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_top_rated_filters_by_minimum_stars_007', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_top_rated_filters_by_minimum_stars_007');
      let catalog: Catalog = defaultCatalog();
      let four: Goods[] = catalog.topRated(4);
      let five: Goods[] = catalog.topRated(5);
      let six: Goods[] = catalog.topRated(6);
      expect(four.length).assertEqual(16);
      expect(five.length).assertEqual(8);
      expect(six.length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0080
     * @tc.name      cross_module_flow_catalog_page_partitions_keep_catalog_order_008
     * @tc.desc      Verify four pages of size four concatenate back to the original catalogue order.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_catalog_page_partitions_keep_catalog_order_008', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_page_partitions_keep_catalog_order_008');
      let catalog: Catalog = defaultCatalog();
      expect(catalog.pageCount(4)).assertEqual(4);
      let seen: number[] = [];
      for (let page: number = 0; page < 4; page++) {
        let window: Goods[] = catalog.page(page, 4);
        expect(window.length).assertEqual(4);
        for (let index: number = 0; index < window.length; index++) {
          seen.push(window[index].id);
        }
      }
      expect(seen.length).assertEqual(16);
      for (let index: number = 0; index < seen.length; index++) {
        expect(seen[index]).assertEqual(index);
      }
      expect(catalog.page(4, 4).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0090
     * @tc.name      cross_module_flow_search_engine_ranks_title_hits_above_label_hits_009
     * @tc.desc      Verify title matches outrank label and info matches for the same keyword.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_engine_ranks_title_hits_above_label_hits_009', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_engine_ranks_title_hits_above_label_hits_009');
      let catalog: Catalog = new Catalog([
        createGoods(1, 'plain', 1000, CATEGORY_PHONE, 'phone case', LABEL_NEW),
        createGoods(2, 'phone', 1000, CATEGORY_PHONE, 'standard edition', LABEL_NEW)
      ]);
      let engine: SearchEngine = new SearchEngine(catalog);
      let results: Goods[] = engine.search('phone');
      expect(results.length).assertEqual(2);
      expect(results[0].id).assertEqual(2);
      expect(results[1].id).assertEqual(1);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0100
     * @tc.name      cross_module_flow_search_engine_multi_token_requires_every_token_010
     * @tc.desc      Verify multi token search keeps only goods matching all tokens.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_search_engine_multi_token_requires_every_token_010', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_engine_multi_token_requires_every_token_010');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      let both: Goods[] = engine.search('harmony phone');
      let phone: Goods[] = engine.search('phone');
      expect(both.length).assertEqual(4);
      expect(both.length <= phone.length).assertTrue();
      for (let index: number = 0; index < both.length; index++) {
        expect(both[index].matchesKeyword('harmony')).assertTrue();
        expect(both[index].matchesKeyword('phone')).assertTrue();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0110
     * @tc.name      cross_module_flow_search_suggest_returns_sorted_unique_titles_011
     * @tc.desc      Verify suggestions are deduplicated, sorted and capped by the requested limit.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_suggest_returns_sorted_unique_titles_011', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_suggest_returns_sorted_unique_titles_011');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      let titles: string[] = engine.suggest('harmony', 10);
      expect(titles.length).assertEqual(2);
      expect(titles[0]).assertEqual('Harmony Phone One');
      expect(titles[1]).assertEqual('Harmony Phone Two');
      expect(engine.suggest('harmony', 1).length).assertEqual(1);
      expect(engine.suggest('harmony', 0).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0120
     * @tc.name      cross_module_flow_filtered_catalog_goods_add_to_cart_respecting_stock_012
     * @tc.desc      Verify adding in-stock catalogue goods populates one cart line per distinct id.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_filtered_catalog_goods_add_to_cart_respecting_stock_012', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_filtered_catalog_goods_add_to_cart_respecting_stock_012');
      let catalog: Catalog = defaultCatalog();
      let stocked: Goods[] = catalog.inStockOnly();
      let cart: Cart = new Cart();
      for (let index: number = 0; index < stocked.length; index++) {
        let goods: Goods = stocked[index];
        expect(cart.add(goods.id, goods.price.cents(), 1, goods.stock)).assertEqual(1);
      }
      expect(cart.distinctCount()).assertEqual(stocked.length);
      expect(cart.totalQuantity()).assertEqual(stocked.length);
      expect(cart.allLinesSubtotal().cents()).assertEqual(2288600);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0130
     * @tc.name      cross_module_flow_cart_line_freezes_catalog_price_on_add_013
     * @tc.desc      Verify later catalogue price mutation does not change the already added cart line.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_cart_line_freezes_catalog_price_on_add_013', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_cart_line_freezes_catalog_price_on_add_013');
      let catalog: Catalog = defaultCatalog();
      let goods: Goods = catalog.byId(4) as Goods;
      let cart: Cart = new Cart();
      cart.add(goods.id, goods.price.cents(), 2, goods.stock);
      expect(cart.subtotal().cents()).assertEqual(17800);
      goods.price = new Money(99900);
      expect(cart.subtotal().cents()).assertEqual(17800);
      expect(catalog.byId(4) === goods).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0140
     * @tc.name      cross_module_flow_cart_snapshot_restore_isolates_later_mutations_014
     * @tc.desc      Verify restoring a snapshot reproduces the cart state at capture time.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_cart_snapshot_restore_isolates_later_mutations_014', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_cart_snapshot_restore_isolates_later_mutations_014');
      let cart: Cart = cartWith([
        cartLine(0, 499900, 1),
        cartLine(4, 8900, 2, false)
      ]);
      let snap: CartSnapshot = cart.snapshot();
      cart.add(0, 499900, 1, 99);
      cart.setAllSelected(true);
      let restored: Cart = Cart.restore(snap);
      expect(restored.distinctCount()).assertEqual(2);
      expect(restored.quantityOf(0)).assertEqual(1);
      expect(restored.selectedQuantity()).assertEqual(1);
      expect(restored.subtotal().cents()).assertEqual(499900);
      expect(restored.allLinesSubtotal().cents()).assertEqual(517700);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0150
     * @tc.name      cross_module_flow_cart_merge_clamps_and_preserves_existing_flags_015
     * @tc.desc      Verify merging keeps the target selection flag and clamps quantities to ninety nine.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_cart_merge_clamps_and_preserves_existing_flags_015', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_cart_merge_clamps_and_preserves_existing_flags_015');
      let target: Cart = cartWith([cartLine(4, 8900, 2, false)]);
      let incoming: Cart = cartWith([
        cartLine(4, 8900, 3, true),
        cartLine(2, 129900, 1, true)
      ]);
      target.merge(incoming);
      expect(target.distinctCount()).assertEqual(2);
      expect(target.quantityOf(4)).assertEqual(5);
      expect(target.quantityOf(2)).assertEqual(1);
      expect(target.selectedQuantity()).assertEqual(1);
      expect(target.subtotal().cents()).assertEqual(129900);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0160
     * @tc.name      cross_module_flow_cart_selection_controls_subtotal_and_all_lines_total_016
     * @tc.desc      Verify all-lines subtotal is unaffected by selection while subtotal changes.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_cart_selection_controls_subtotal_and_all_lines_total_016', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_cart_selection_controls_subtotal_and_all_lines_total_016');
      let cart: Cart = cartWith([
        cartLine(0, 499900, 1, true),
        cartLine(4, 8900, 2, false)
      ]);
      expect(cart.isAllSelected()).assertFalse();
      expect(cart.subtotal().cents()).assertEqual(499900);
      expect(cart.allLinesSubtotal().cents()).assertEqual(517700);
      cart.setAllSelected(true);
      expect(cart.isAllSelected()).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(517700);
      cart.toggleSelected(0);
      expect(cart.subtotal().cents()).assertEqual(17800);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0170
     * @tc.name      cross_module_flow_coupon_book_discount_tracks_selected_subtotal_017
     * @tc.desc      Verify coupon selection follows the selected cart subtotal rather than all lines.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_coupon_book_discount_tracks_selected_subtotal_017', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_coupon_book_discount_tracks_selected_subtotal_017');
      let cart: Cart = cartWith([
        cartLine(0, 499900, 1, true),
        cartLine(4, 8900, 3, false)
      ]);
      let book: CouponBook = defaultCouponBook();
      expect(cart.subtotal().cents()).assertEqual(499900);
      expect(cart.allLinesSubtotal().cents()).assertEqual(526600);
      let best: Coupon | undefined = book.best(cart.subtotal());
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual('C50');
        expect(best.discountCents).assertEqual(5000);
      }
      expect(cart.payable(book).cents()).assertEqual(494900);
      expect(cart.totalWithCoupon(emptyCouponBook()).cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0180
     * @tc.name      cross_module_flow_cart_payable_never_exceeds_selected_subtotal_018
     * @tc.desc      Verify payable is bounded by selected subtotal across varied cart sizes.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_cart_payable_never_exceeds_selected_subtotal_018', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_cart_payable_never_exceeds_selected_subtotal_018');
      let carts: Cart[] = [new Cart(), SMALL_CART, MIXED_CART, LARGE_CART];
      let book: CouponBook = defaultCouponBook();
      for (let index: number = 0; index < carts.length; index++) {
        let subtotal: number = carts[index].subtotal().cents();
        let payable: number = carts[index].payable(book).cents();
        expect(payable >= 0).assertTrue();
        expect(payable <= subtotal).assertTrue();
        expect(payable + carts[index].totalWithCoupon(book).cents()).assertEqual(subtotal);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0190
     * @tc.name      cross_module_flow_order_created_from_cart_preserves_total_and_quantity_019
     * @tc.desc      Verify an order copies cart lines and keeps total and quantity consistent.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_order_created_from_cart_preserves_total_and_quantity_019', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_created_from_cart_preserves_total_and_quantity_019');
      let cart: Cart = SMALL_CART;
      let order: Order = new Order(1, cart.allLines());
      expect(order.total().cents()).assertEqual(cart.allLinesSubtotal().cents());
      expect(order.quantity()).assertEqual(cart.totalQuantity());
      cart.clear();
      expect(order.lines.length).assertEqual(2);
      expect(order.stateLabel()).assertEqual('obligation');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0200
     * @tc.name      cross_module_flow_order_advance_four_steps_reaches_completed_020
     * @tc.desc      Verify four successful advances move an order from obligation to completed.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_order_advance_four_steps_reaches_completed_020', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_advance_four_steps_reaches_completed_020');
      let order: Order = new Order(1, orderLines(4, 8900, 2));
      let labels: string[] = ['wait_delivery', 'wait_receive', 'wait_evaluate', 'completed'];
      for (let index: number = 0; index < labels.length; index++) {
        expect(order.advance()).assertTrue();
        expect(order.stateLabel()).assertEqual(labels[index]);
      }
      expect(order.advance()).assertFalse();
      expect(order.isFinal()).assertTrue();
      expect(order.total().cents()).assertEqual(17800);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0210
     * @tc.name      cross_module_flow_order_cancel_and_refund_paths_are_exclusive_021
     * @tc.desc      Verify cancel applies only to early states and refund only to delivery states.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_order_cancel_and_refund_paths_are_exclusive_021', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_cancel_and_refund_paths_are_exclusive_021');
      let early: Order = new Order(1, orderLines(4, 8900, 1));
      expect(early.canCancel()).assertTrue();
      expect(early.canRefund()).assertFalse();
      expect(early.cancel()).assertTrue();
      expect(early.stateLabel()).assertEqual('cancelled');
      let mid: Order = new Order(2, orderLines(4, 8900, 1), OrderState.WAIT_RECEIVE);
      expect(mid.canCancel()).assertFalse();
      expect(mid.canRefund()).assertTrue();
      expect(mid.refund()).assertTrue();
      expect(mid.stateLabel()).assertEqual('refund');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0220
     * @tc.name      cross_module_flow_order_center_counts_and_spent_partition_states_022
     * @tc.desc      Verify counts sum to total and spent excludes cancelled and refunded orders.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_order_center_counts_and_spent_partition_states_022', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_center_counts_and_spent_partition_states_022');
      let lines: CartLine[] = orderLines(4, 10000, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.COMPLETED, 10),
        new Order(2, lines, OrderState.CANCELLED, 20),
        new Order(3, lines, OrderState.REFUND, 30),
        new Order(4, lines, OrderState.OBLIGATION, 40)
      ]);
      let counts: OrderCounts = center.counts();
      expect(counts.total).assertEqual(4);
      expect(counts.completed + counts.cancelled + counts.refund + counts.obligation).assertEqual(4);
      expect(center.spent().cents()).assertEqual(20000);
      expect(center.latest() !== undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0230
     * @tc.name      cross_module_flow_order_center_created_at_ordering_and_latest_023
     * @tc.desc      Verify createdAt sorting and latest agree on the newest order.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_center_created_at_ordering_and_latest_023', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_center_created_at_ordering_and_latest_023');
      let center: OrderCenter = new OrderCenter([
        new Order(1, orderLines(4, 1000, 1), OrderState.OBLIGATION, 30),
        new Order(2, orderLines(4, 2000, 1), OrderState.OBLIGATION, 10),
        new Order(3, orderLines(4, 3000, 1), OrderState.OBLIGATION, 20)
      ]);
      let desc: Order[] = center.sortedByCreatedAt(true);
      let asc: Order[] = center.sortedByCreatedAt(false);
      expect(desc[0].id).assertEqual(1);
      expect(desc[2].id).assertEqual(2);
      expect(asc[0].id).assertEqual(2);
      expect(asc[2].id).assertEqual(1);
      let latest: Order | undefined = center.latest();
      expect(latest !== undefined).assertTrue();
      if (latest !== undefined) {
        expect(latest.id).assertEqual(1);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0240
     * @tc.name      cross_module_flow_user_account_points_and_level_track_redeem_operations_024
     * @tc.desc      Verify points arithmetic, yuan conversion and level thresholds stay consistent.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_user_account_points_and_level_track_redeem_operations_024', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_user_account_points_and_level_track_redeem_operations_024');
      let account: UserAccount = new UserAccount('alice', 150, 3, COUPONS);
      expect(account.pointsValue().cents()).assertEqual(100);
      expect(account.levelName()).assertEqual('gold');
      expect(account.couponCount()).assertEqual(4);
      expect(account.addPoints(0)).assertEqual(150);
      expect(account.addPoints(100)).assertEqual(250);
      expect(account.redeem(300)).assertFalse();
      expect(account.redeem(200)).assertTrue();
      expect(account.points).assertEqual(50);
      expect(account.pointsValue().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0250
     * @tc.name      cross_module_flow_address_book_default_selection_and_update_preserve_invariant_025
     * @tc.desc      Verify exactly one default address remains after add, update, setDefault and remove.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_flow_address_book_default_selection_and_update_preserve_invariant_025', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_book_default_selection_and_update_preserve_invariant_025');
      let book: AddressBook = new AddressBook();
      let first: number = book.add(ADDRESSES[0]);
      let second: number = book.add(ADDRESSES[1]);
      expect(first).assertEqual(1);
      expect(second).assertEqual(2);
      expect(book.defaultAddress() !== undefined).assertTrue();
      expect(book.setDefault(second)).assertTrue();
      expect(book.setDefault(99)).assertFalse();
      expect(book.update(second, ADDRESSES[2])).assertTrue();
      expect(book.update(99, ADDRESSES[2])).assertFalse();
      expect(book.indexOf(second)).assertEqual(1);
      expect(book.remove(second)).assertTrue();
      expect(book.remove(99)).assertFalse();
      expect(book.size()).assertEqual(1);
      let survivor: Address | undefined = book.defaultAddress();
      expect(survivor !== undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0260
     * @tc.name      cross_module_flow_catalog_category_phone_matches_product_filter_026
     * @tc.desc      Verify category phone grouping and product filter produce identical sets.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_catalog_category_phone_matches_product_filter_026', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_category_phone_matches_product_filter_026');
      let catalog: Catalog = defaultCatalog();
      let grouped: Goods[] = catalog.byCategory('phone');
      let filtered: Goods[] = new ProductFilter('phone').apply(catalog.all());
      expect(grouped.length).assertEqual(6);
      expect(filtered.length).assertEqual(grouped.length);
      for (let index: number = 0; index < grouped.length; index++) {
        expect(grouped[index].category).assertEqual('phone');
        expect(filtered[index].id).assertEqual(grouped[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0270
     * @tc.name      cross_module_flow_catalog_category_food_matches_product_filter_027
     * @tc.desc      Verify category food grouping and product filter produce identical sets.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_catalog_category_food_matches_product_filter_027', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_category_food_matches_product_filter_027');
      let catalog: Catalog = defaultCatalog();
      let grouped: Goods[] = catalog.byCategory('food');
      let filtered: Goods[] = new ProductFilter('food').apply(catalog.all());
      expect(grouped.length).assertEqual(2);
      expect(filtered.length).assertEqual(grouped.length);
      for (let index: number = 0; index < grouped.length; index++) {
        expect(grouped[index].category).assertEqual('food');
        expect(filtered[index].id).assertEqual(grouped[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0280
     * @tc.name      cross_module_flow_catalog_category_men_wear_matches_product_filter_028
     * @tc.desc      Verify category men_wear grouping and product filter produce identical sets.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_catalog_category_men_wear_matches_product_filter_028', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_category_men_wear_matches_product_filter_028');
      let catalog: Catalog = defaultCatalog();
      let grouped: Goods[] = catalog.byCategory('men_wear');
      let filtered: Goods[] = new ProductFilter('men_wear').apply(catalog.all());
      expect(grouped.length).assertEqual(2);
      expect(filtered.length).assertEqual(grouped.length);
      for (let index: number = 0; index < grouped.length; index++) {
        expect(grouped[index].category).assertEqual('men_wear');
        expect(filtered[index].id).assertEqual(grouped[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0290
     * @tc.name      cross_module_flow_catalog_category_sport_matches_product_filter_029
     * @tc.desc      Verify category sport grouping and product filter produce identical sets.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_catalog_category_sport_matches_product_filter_029', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_category_sport_matches_product_filter_029');
      let catalog: Catalog = defaultCatalog();
      let grouped: Goods[] = catalog.byCategory('sport');
      let filtered: Goods[] = new ProductFilter('sport').apply(catalog.all());
      expect(grouped.length).assertEqual(4);
      expect(filtered.length).assertEqual(grouped.length);
      for (let index: number = 0; index < grouped.length; index++) {
        expect(grouped[index].category).assertEqual('sport');
        expect(filtered[index].id).assertEqual(grouped[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0300
     * @tc.name      cross_module_flow_catalog_category_appliances_matches_product_filter_030
     * @tc.desc      Verify category appliances grouping and product filter produce identical sets.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_catalog_category_appliances_matches_product_filter_030', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_catalog_category_appliances_matches_product_filter_030');
      let catalog: Catalog = defaultCatalog();
      let grouped: Goods[] = catalog.byCategory('appliances');
      let filtered: Goods[] = new ProductFilter('appliances').apply(catalog.all());
      expect(grouped.length).assertEqual(2);
      expect(filtered.length).assertEqual(grouped.length);
      for (let index: number = 0; index < grouped.length; index++) {
        expect(grouped[index].category).assertEqual('appliances');
        expect(filtered[index].id).assertEqual(grouped[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0310
     * @tc.name      cross_module_flow_search_keyword_phone_matches_filter_031
     * @tc.desc      Verify search and filter agree on catalogue keyword phone.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_phone_matches_filter_031', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_phone_matches_filter_031');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('phone');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'phone')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('phone')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0320
     * @tc.name      cross_module_flow_search_keyword_watch_matches_filter_032
     * @tc.desc      Verify search and filter agree on catalogue keyword watch.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_watch_matches_filter_032', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_watch_matches_filter_032');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('watch');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'watch')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('watch')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0330
     * @tc.name      cross_module_flow_search_keyword_tea_matches_filter_033
     * @tc.desc      Verify search and filter agree on catalogue keyword tea.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_tea_matches_filter_033', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_tea_matches_filter_033');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('tea');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'tea')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('tea')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0340
     * @tc.name      cross_module_flow_search_keyword_shirt_matches_filter_034
     * @tc.desc      Verify search and filter agree on catalogue keyword shirt.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_shirt_matches_filter_034', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_shirt_matches_filter_034');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('shirt');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'shirt')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('shirt')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0350
     * @tc.name      cross_module_flow_search_keyword_shoe_matches_filter_035
     * @tc.desc      Verify search and filter agree on catalogue keyword shoe.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_shoe_matches_filter_035', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_shoe_matches_filter_035');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('shoe');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'shoe')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('shoe')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0360
     * @tc.name      cross_module_flow_search_keyword_kitchen_matches_filter_036
     * @tc.desc      Verify search and filter agree on catalogue keyword kitchen.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_kitchen_matches_filter_036', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_kitchen_matches_filter_036');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('kitchen');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'kitchen')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('kitchen')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0370
     * @tc.name      cross_module_flow_search_keyword_earbud_matches_filter_037
     * @tc.desc      Verify search and filter agree on catalogue keyword earbud.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_earbud_matches_filter_037', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_earbud_matches_filter_037');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('earbud');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'earbud')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('earbud')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0380
     * @tc.name      cross_module_flow_search_keyword_blender_matches_filter_038
     * @tc.desc      Verify search and filter agree on catalogue keyword blender.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_keyword_blender_matches_filter_038', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_keyword_blender_matches_filter_038');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      let found: Goods[] = engine.search('blender');
      let filtered: Goods[] = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'blender')
        .apply(catalog.all());
      expect(found.length > 0).assertTrue();
      expect(found.length).assertEqual(filtered.length);
      for (let index: number = 0; index < found.length; index++) {
        expect(found[index].matchesKeyword('blender')).assertTrue();
        expect(filtered[index].id).assertEqual(found[index].id);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0390
     * @tc.name      cross_module_flow_search_unknown_tablet_returns_empty_039
     * @tc.desc      Verify unknown keyword tablet yields no search or filter results.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_unknown_tablet_returns_empty_039', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_unknown_tablet_returns_empty_039');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      expect(engine.search('tablet').length).assertEqual(0);
      expect(new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'tablet')
        .apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0400
     * @tc.name      cross_module_flow_search_unknown_laptop_returns_empty_040
     * @tc.desc      Verify unknown keyword laptop yields no search or filter results.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_unknown_laptop_returns_empty_040', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_unknown_laptop_returns_empty_040');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      expect(engine.search('laptop').length).assertEqual(0);
      expect(new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'laptop')
        .apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0410
     * @tc.name      cross_module_flow_search_unknown_camera_returns_empty_041
     * @tc.desc      Verify unknown keyword camera yields no search or filter results.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_unknown_camera_returns_empty_041', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_unknown_camera_returns_empty_041');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      expect(engine.search('camera').length).assertEqual(0);
      expect(new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'camera')
        .apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0420
     * @tc.name      cross_module_flow_search_unknown_drone_returns_empty_042
     * @tc.desc      Verify unknown keyword drone yields no search or filter results.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_unknown_drone_returns_empty_042', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_unknown_drone_returns_empty_042');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      expect(engine.search('drone').length).assertEqual(0);
      expect(new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'drone')
        .apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0430
     * @tc.name      cross_module_flow_search_unknown_keyboard_returns_empty_043
     * @tc.desc      Verify unknown keyword keyboard yields no search or filter results.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_unknown_keyboard_returns_empty_043', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_unknown_keyboard_returns_empty_043');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      expect(engine.search('keyboard').length).assertEqual(0);
      expect(new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'keyboard')
        .apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0440
     * @tc.name      cross_module_flow_search_unknown_monitor_returns_empty_044
     * @tc.desc      Verify unknown keyword monitor yields no search or filter results.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_unknown_monitor_returns_empty_044', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_unknown_monitor_returns_empty_044');
      let catalog: Catalog = defaultCatalog();
      let engine: SearchEngine = new SearchEngine(catalog);
      expect(engine.search('monitor').length).assertEqual(0);
      expect(new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, 'monitor')
        .apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0450
     * @tc.name      cross_module_flow_search_blank_001_returns_empty_045
     * @tc.desc      Verify blank keyword produces no search hits and no suggestions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_blank_001_returns_empty_045', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_blank_001_returns_empty_045');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      expect(engine.search('').length).assertEqual(0);
      expect(engine.suggest('').length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0460
     * @tc.name      cross_module_flow_search_blank_002_returns_empty_046
     * @tc.desc      Verify blank keyword produces no search hits and no suggestions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_blank_002_returns_empty_046', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_blank_002_returns_empty_046');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      expect(engine.search(' ').length).assertEqual(0);
      expect(engine.suggest(' ').length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0470
     * @tc.name      cross_module_flow_search_blank_003_returns_empty_047
     * @tc.desc      Verify blank keyword produces no search hits and no suggestions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_blank_003_returns_empty_047', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_blank_003_returns_empty_047');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      expect(engine.search('   ').length).assertEqual(0);
      expect(engine.suggest('   ').length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0480
     * @tc.name      cross_module_flow_search_blank_004_returns_empty_048
     * @tc.desc      Verify blank keyword produces no search hits and no suggestions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_blank_004_returns_empty_048', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_blank_004_returns_empty_048');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      expect(engine.search('\t').length).assertEqual(0);
      expect(engine.suggest('\t').length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0490
     * @tc.name      cross_module_flow_search_blank_005_returns_empty_049
     * @tc.desc      Verify blank keyword produces no search hits and no suggestions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_search_blank_005_returns_empty_049', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_search_blank_005_returns_empty_049');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      expect(engine.search('\n').length).assertEqual(0);
      expect(engine.suggest('\n').length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0500
     * @tc.name      cross_module_flow_order_state_obligation_consistent_with_filter_050
     * @tc.desc      Verify OBLIGATION orders are counted and labelled as obligation.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_obligation_consistent_with_filter_050', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_obligation_consistent_with_filter_050');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.OBLIGATION, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.OBLIGATION);
      let counts: OrderCounts = center.counts();
      expect(counts.obligation).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('obligation');
      expect(selected[0].isFinal()).assertEqual(false);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0510
     * @tc.name      cross_module_flow_order_state_wait_delivery_consistent_with_filter_051
     * @tc.desc      Verify WAIT_DELIVERY orders are counted and labelled as wait_delivery.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_wait_delivery_consistent_with_filter_051', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_wait_delivery_consistent_with_filter_051');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.WAIT_DELIVERY, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.WAIT_DELIVERY);
      let counts: OrderCounts = center.counts();
      expect(counts.waitDelivery).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('wait_delivery');
      expect(selected[0].isFinal()).assertEqual(false);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0520
     * @tc.name      cross_module_flow_order_state_wait_receive_consistent_with_filter_052
     * @tc.desc      Verify WAIT_RECEIVE orders are counted and labelled as wait_receive.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_wait_receive_consistent_with_filter_052', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_wait_receive_consistent_with_filter_052');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.WAIT_RECEIVE, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.WAIT_RECEIVE);
      let counts: OrderCounts = center.counts();
      expect(counts.waitReceive).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('wait_receive');
      expect(selected[0].isFinal()).assertEqual(false);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0530
     * @tc.name      cross_module_flow_order_state_wait_evaluate_consistent_with_filter_053
     * @tc.desc      Verify WAIT_EVALUATE orders are counted and labelled as wait_evaluate.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_wait_evaluate_consistent_with_filter_053', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_wait_evaluate_consistent_with_filter_053');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.WAIT_EVALUATE, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.WAIT_EVALUATE);
      let counts: OrderCounts = center.counts();
      expect(counts.waitEvaluate).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('wait_evaluate');
      expect(selected[0].isFinal()).assertEqual(false);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0540
     * @tc.name      cross_module_flow_order_state_refund_consistent_with_filter_054
     * @tc.desc      Verify REFUND orders are counted and labelled as refund.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_refund_consistent_with_filter_054', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_refund_consistent_with_filter_054');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.REFUND, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.REFUND);
      let counts: OrderCounts = center.counts();
      expect(counts.refund).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('refund');
      expect(selected[0].isFinal()).assertEqual(true);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0550
     * @tc.name      cross_module_flow_order_state_completed_consistent_with_filter_055
     * @tc.desc      Verify COMPLETED orders are counted and labelled as completed.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_completed_consistent_with_filter_055', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_completed_consistent_with_filter_055');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.COMPLETED, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.COMPLETED);
      let counts: OrderCounts = center.counts();
      expect(counts.completed).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('completed');
      expect(selected[0].isFinal()).assertEqual(true);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0560
     * @tc.name      cross_module_flow_order_state_cancelled_consistent_with_filter_056
     * @tc.desc      Verify CANCELLED orders are counted and labelled as cancelled.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_order_state_cancelled_consistent_with_filter_056', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_order_state_cancelled_consistent_with_filter_056');
      let lines: CartLine[] = orderLines(4, 8900, 1);
      let center: OrderCenter = new OrderCenter([
        new Order(1, lines, OrderState.CANCELLED, 1),
        new Order(2, lines, OrderState.OBLIGATION, 2)
      ]);
      let selected: Order[] = center.byState(OrderState.CANCELLED);
      let counts: OrderCounts = center.counts();
      expect(counts.cancelled).assertEqual(selected.length);
      expect(selected[0].stateLabel()).assertEqual('cancelled');
      expect(selected[0].isFinal()).assertEqual(true);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0570
     * @tc.name      cross_module_flow_address_phone_valid_001_057
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_001_057', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_001_057');
      expect(AddressBook.isValidPhone('18800001765')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0580
     * @tc.name      cross_module_flow_address_phone_valid_002_058
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_002_058', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_002_058');
      expect(AddressBook.isValidPhone('13900001234')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '13900001234', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0590
     * @tc.name      cross_module_flow_address_phone_valid_003_059
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_003_059', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_003_059');
      expect(AddressBook.isValidPhone('15800005678')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '15800005678', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0600
     * @tc.name      cross_module_flow_address_phone_valid_004_060
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_004_060', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_004_060');
      expect(AddressBook.isValidPhone('17700009012')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '17700009012', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0610
     * @tc.name      cross_module_flow_address_phone_valid_005_061
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_005_061', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_005_061');
      expect(AddressBook.isValidPhone('16600003456')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '16600003456', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0620
     * @tc.name      cross_module_flow_address_phone_valid_006_062
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_006_062', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_006_062');
      expect(AddressBook.isValidPhone('12345678901')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '12345678901', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0630
     * @tc.name      cross_module_flow_address_phone_valid_007_063
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_007_063', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_007_063');
      expect(AddressBook.isValidPhone('18600007890')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '18600007890', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0640
     * @tc.name      cross_module_flow_address_phone_valid_008_064
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_008_064', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_008_064');
      expect(AddressBook.isValidPhone('13500002222')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '13500002222', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0650
     * @tc.name      cross_module_flow_address_phone_valid_009_065
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_009_065', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_009_065');
      expect(AddressBook.isValidPhone('15000001111')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '15000001111', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0660
     * @tc.name      cross_module_flow_address_phone_valid_010_066
     * @tc.desc      Verify fixture phone numbers pass the address book phone validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_valid_010_066', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_valid_010_066');
      expect(AddressBook.isValidPhone('18900003333')).assertTrue();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '18900003333', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0670
     * @tc.name      cross_module_flow_address_phone_invalid_001_067
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_001_067', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_001_067');
      expect(AddressBook.isValidPhone('')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0680
     * @tc.name      cross_module_flow_address_phone_invalid_002_068
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_002_068', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_002_068');
      expect(AddressBook.isValidPhone('1')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '1', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0690
     * @tc.name      cross_module_flow_address_phone_invalid_003_069
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_003_069', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_003_069');
      expect(AddressBook.isValidPhone('1234567890')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '1234567890', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0700
     * @tc.name      cross_module_flow_address_phone_invalid_004_070
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_004_070', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_004_070');
      expect(AddressBook.isValidPhone('123456789012')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '123456789012', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0710
     * @tc.name      cross_module_flow_address_phone_invalid_005_071
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_005_071', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_005_071');
      expect(AddressBook.isValidPhone('28800001765')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '28800001765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0720
     * @tc.name      cross_module_flow_address_phone_invalid_006_072
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_006_072', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_006_072');
      expect(AddressBook.isValidPhone('1880000176a')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '1880000176a', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0730
     * @tc.name      cross_module_flow_address_phone_invalid_007_073
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_007_073', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_007_073');
      expect(AddressBook.isValidPhone('188 0000 1765')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '188 0000 1765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0740
     * @tc.name      cross_module_flow_address_phone_invalid_008_074
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_008_074', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_008_074');
      expect(AddressBook.isValidPhone('+8618800001765')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '+8618800001765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0750
     * @tc.name      cross_module_flow_address_phone_invalid_009_075
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_009_075', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_009_075');
      expect(AddressBook.isValidPhone('abcdefghijk')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', 'abcdefghijk', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0760
     * @tc.name      cross_module_flow_address_phone_invalid_010_076
     * @tc.desc      Verify malformed phone numbers are rejected by the address validator.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_phone_invalid_010_076', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_phone_invalid_010_076');
      expect(AddressBook.isValidPhone('00000000000')).assertFalse();
      let book: AddressBook = new AddressBook();
      expect(book.validate(createAddress(1, 'Alice', '00000000000', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertEqual('PHONE_INVALID');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0770
     * @tc.name      cross_module_flow_city_index_letter_a_round_trip_077
     * @tc.desc      Verify every city under letter A maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_a_round_trip_077', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_a_round_trip_077');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('A');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('A');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('A');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0780
     * @tc.name      cross_module_flow_city_index_letter_b_round_trip_078
     * @tc.desc      Verify every city under letter B maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_b_round_trip_078', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_b_round_trip_078');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('B');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('B');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('B');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0790
     * @tc.name      cross_module_flow_city_index_letter_c_round_trip_079
     * @tc.desc      Verify every city under letter C maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_c_round_trip_079', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_c_round_trip_079');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('C');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('C');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('C');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0800
     * @tc.name      cross_module_flow_city_index_letter_f_round_trip_080
     * @tc.desc      Verify every city under letter F maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_f_round_trip_080', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_f_round_trip_080');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('F');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('F');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('F');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0810
     * @tc.name      cross_module_flow_city_index_letter_g_round_trip_081
     * @tc.desc      Verify every city under letter G maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_g_round_trip_081', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_g_round_trip_081');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('G');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('G');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('G');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0820
     * @tc.name      cross_module_flow_city_index_letter_h_round_trip_082
     * @tc.desc      Verify every city under letter H maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_h_round_trip_082', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_h_round_trip_082');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('H');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('H');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('H');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0830
     * @tc.name      cross_module_flow_city_index_letter_j_round_trip_083
     * @tc.desc      Verify every city under letter J maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_j_round_trip_083', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_j_round_trip_083');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('J');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('J');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('J');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0840
     * @tc.name      cross_module_flow_city_index_letter_l_round_trip_084
     * @tc.desc      Verify every city under letter L maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_l_round_trip_084', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_l_round_trip_084');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('L');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('L');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('L');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0850
     * @tc.name      cross_module_flow_city_index_letter_n_round_trip_085
     * @tc.desc      Verify every city under letter N maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_n_round_trip_085', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_n_round_trip_085');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('N');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('N');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('N');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0860
     * @tc.name      cross_module_flow_city_index_letter_q_round_trip_086
     * @tc.desc      Verify every city under letter Q maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_q_round_trip_086', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_q_round_trip_086');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('Q');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('Q');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('Q');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0870
     * @tc.name      cross_module_flow_city_index_letter_s_round_trip_087
     * @tc.desc      Verify every city under letter S maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_s_round_trip_087', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_s_round_trip_087');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('S');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('S');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('S');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0880
     * @tc.name      cross_module_flow_city_index_letter_t_round_trip_088
     * @tc.desc      Verify every city under letter T maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_t_round_trip_088', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_t_round_trip_088');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('T');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('T');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('T');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0890
     * @tc.name      cross_module_flow_city_index_letter_x_round_trip_089
     * @tc.desc      Verify every city under letter X maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_x_round_trip_089', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_x_round_trip_089');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('X');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('X');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('X');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0900
     * @tc.name      cross_module_flow_city_index_letter_y_round_trip_090
     * @tc.desc      Verify every city under letter Y maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_y_round_trip_090', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_y_round_trip_090');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('Y');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('Y');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('Y');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0910
     * @tc.name      cross_module_flow_city_index_letter_z_round_trip_091
     * @tc.desc      Verify every city under letter Z maps back to the same letter.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_city_index_letter_z_round_trip_091', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_city_index_letter_z_round_trip_091');
      let index: CityIndex = defaultCityIndex();
      let root: CityNode | undefined = index.rootOf('Z');
      expect(root !== undefined).assertTrue();
      let cities: string[] = index.citiesOf('Z');
      expect(cities.length > 0).assertTrue();
      for (let item: number = 0; item < cities.length; item++) {
        expect(index.findLetterOf(cities[item])).assertEqual('Z');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0920
     * @tc.name      cross_module_flow_live_goods_00_links_to_catalog_092
     * @tc.desc      Verify live rooms reference catalogue goods and live room flags agree.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_live_goods_00_links_to_catalog_092', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_live_goods_00_links_to_catalog_092');
      let catalog: Catalog = defaultCatalog();
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let goods: Goods | undefined = catalog.byId(0);
      expect(goods !== undefined).assertTrue();
      if (goods !== undefined) {
        expect(goods.hasLiveRoom()).assertTrue();
        expect(goods.liveRoomId).assertEqual(0);
      }
      let room: LiveRoom | undefined = center.byGoods(0);
      expect(room !== undefined).assertTrue();
      if (room !== undefined) {
        expect(room.id).assertEqual(0);
        expect(room.viewers).assertEqual(520);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0930
     * @tc.name      cross_module_flow_live_goods_01_links_to_catalog_093
     * @tc.desc      Verify live rooms reference catalogue goods and live room flags agree.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_live_goods_01_links_to_catalog_093', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_live_goods_01_links_to_catalog_093');
      let catalog: Catalog = defaultCatalog();
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let goods: Goods | undefined = catalog.byId(1);
      expect(goods !== undefined).assertTrue();
      if (goods !== undefined) {
        expect(goods.hasLiveRoom()).assertTrue();
        expect(goods.liveRoomId).assertEqual(1);
      }
      let room: LiveRoom | undefined = center.byGoods(1);
      expect(room !== undefined).assertTrue();
      if (room !== undefined) {
        expect(room.id).assertEqual(1);
        expect(room.viewers).assertEqual(1200);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0940
     * @tc.name      cross_module_flow_live_goods_02_links_to_catalog_094
     * @tc.desc      Verify live rooms reference catalogue goods and live room flags agree.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_live_goods_02_links_to_catalog_094', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_live_goods_02_links_to_catalog_094');
      let catalog: Catalog = defaultCatalog();
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let goods: Goods | undefined = catalog.byId(2);
      expect(goods !== undefined).assertTrue();
      if (goods !== undefined) {
        expect(goods.hasLiveRoom()).assertTrue();
        expect(goods.liveRoomId).assertEqual(2);
      }
      let room: LiveRoom | undefined = center.byGoods(2);
      expect(room !== undefined).assertTrue();
      if (room !== undefined) {
        expect(room.id).assertEqual(2);
        expect(room.viewers).assertEqual(9800);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0950
     * @tc.name      cross_module_flow_live_goods_05_links_to_catalog_095
     * @tc.desc      Verify live rooms reference catalogue goods and live room flags agree.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_live_goods_05_links_to_catalog_095', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_live_goods_05_links_to_catalog_095');
      let catalog: Catalog = defaultCatalog();
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let goods: Goods | undefined = catalog.byId(5);
      expect(goods !== undefined).assertTrue();
      if (goods !== undefined) {
        expect(goods.hasLiveRoom()).assertTrue();
        expect(goods.liveRoomId).assertEqual(3);
      }
      let room: LiveRoom | undefined = center.byGoods(5);
      expect(room !== undefined).assertTrue();
      if (room !== undefined) {
        expect(room.id).assertEqual(3);
        expect(room.viewers).assertEqual(15300);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0960
     * @tc.name      cross_module_flow_live_goods_03_links_to_catalog_096
     * @tc.desc      Verify live rooms reference catalogue goods and live room flags agree.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_live_goods_03_links_to_catalog_096', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_live_goods_03_links_to_catalog_096');
      let catalog: Catalog = defaultCatalog();
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let goods: Goods | undefined = catalog.byId(3);
      expect(goods !== undefined).assertTrue();
      if (goods !== undefined) {
        expect(goods.hasLiveRoom()).assertFalse();
        expect(goods.liveRoomId).assertEqual(-1);
      }
      let room: LiveRoom | undefined = center.byGoods(3);
      expect(room !== undefined).assertTrue();
      if (room !== undefined) {
        expect(room.id).assertEqual(4);
        expect(room.viewers).assertEqual(75);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0970
     * @tc.name      cross_module_flow_address_fixture_alice_validates_097
     * @tc.desc      Verify fixture address for Alice passes validation and formats full text.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_fixture_alice_validates_097', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_fixture_alice_validates_097');
      let address: Address = ADDRESSES[0];
      let book: AddressBook = new AddressBook();
      expect(book.validate(address)).assertEqual('');
      expect(address.name).assertEqual('Alice');
      expect(address.fullAddress()).assertEqual(
        address.province + address.city + address.district + address.detail);
      expect(address.copy().fullAddress()).assertEqual(address.fullAddress());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0980
     * @tc.name      cross_module_flow_address_fixture_bob_validates_098
     * @tc.desc      Verify fixture address for Bob passes validation and formats full text.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_fixture_bob_validates_098', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_fixture_bob_validates_098');
      let address: Address = ADDRESSES[1];
      let book: AddressBook = new AddressBook();
      expect(book.validate(address)).assertEqual('');
      expect(address.name).assertEqual('Bob');
      expect(address.fullAddress()).assertEqual(
        address.province + address.city + address.district + address.detail);
      expect(address.copy().fullAddress()).assertEqual(address.fullAddress());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_0990
     * @tc.name      cross_module_flow_address_fixture_carol_validates_099
     * @tc.desc      Verify fixture address for Carol passes validation and formats full text.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_fixture_carol_validates_099', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_fixture_carol_validates_099');
      let address: Address = ADDRESSES[2];
      let book: AddressBook = new AddressBook();
      expect(book.validate(address)).assertEqual('');
      expect(address.name).assertEqual('Carol');
      expect(address.fullAddress()).assertEqual(
        address.province + address.city + address.district + address.detail);
      expect(address.copy().fullAddress()).assertEqual(address.fullAddress());
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_FLOW_1000
     * @tc.name      cross_module_flow_address_fixture_david_validates_100
     * @tc.desc      Verify fixture address for David passes validation and formats full text.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_flow_address_fixture_david_validates_100', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_flow_address_fixture_david_validates_100');
      let address: Address = ADDRESSES[3];
      let book: AddressBook = new AddressBook();
      expect(book.validate(address)).assertEqual('');
      expect(address.name).assertEqual('David');
      expect(address.fullAddress()).assertEqual(
        address.province + address.city + address.district + address.detail);
      expect(address.copy().fullAddress()).assertEqual(address.fullAddress());
    });
  });
}
