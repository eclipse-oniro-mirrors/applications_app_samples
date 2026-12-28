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
  BreakpointUtil,
  Cart,
  CartLine,
  CartSnapshot,
  Catalog,
  CityIndex,
  CityNode,
  Comment,
  Coupon,
  CouponBook,
  DetailModel,
  EmitterEvent,
  Goods,
  LiveCenter,
  LiveRoom,
  Money,
  Order,
  OrderCenter,
  OrderCounts,
  OrderState,
  PagedResult,
  ProductFilter,
  SearchEngine,
  ShopUrl,
  TaskQueue,
  UserAccount,
  Valuation
} from '../Shared/ShopModel';
import {
  ADDRESSES,
  COUPONS,
  INVALID_PHONES,
  LIVE_ROOMS,
  PHONE_SAMPLES,
  cartLine,
  cartWith,
  createAddress,
  createGoods,
  defaultCatalog,
  defaultCityIndex,
  defaultCouponBook,
  detailFor,
  emptyCouponBook,
  orderLines
} from '../Shared/TestData';
import { throwsSync } from '../Shared/AsyncSupport';
import { yieldToEventLoop } from '../Shared/TestDriver';

const DOMAIN: number = 0x0000;
const TAG: string = 'OrangeShoppingTest';

export default function crossModuleInvariantContractTest() {
  describe('OrangeShoppingCrossModuleInvariantContract', () => {
    beforeAll(() => {
      hilog.info(DOMAIN, TAG, '%{public}s', 'cross module invariant contract suite prepared');
    });

    afterEach(async () => {
      await yieldToEventLoop();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0010
     * @tc.name      cross_module_invariant_money_zero_and_sign_predicates_001
     * @tc.desc      Verify Money.zero exposes zero value and sign predicates with positive and negative amounts.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_money_zero_and_sign_predicates_001', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_money_zero_and_sign_predicates_001');
      let zero: Money = Money.zero();
      expect(zero.cents()).assertEqual(0);
      expect(zero.isZero()).assertTrue();
      expect(zero.isPositive()).assertFalse();
      expect(zero.isNegative()).assertFalse();
      let positive: Money = new Money(1);
      expect(positive.isZero()).assertFalse();
      expect(positive.isPositive()).assertTrue();
      expect(positive.isNegative()).assertFalse();
      let negative: Money = new Money(-1);
      expect(negative.isZero()).assertFalse();
      expect(negative.isPositive()).assertFalse();
      expect(negative.isNegative()).assertTrue();
      expect(negative.clampAtZero().isZero()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0020
     * @tc.name      cross_module_invariant_money_arithmetic_preserves_integer_cents_002
     * @tc.desc      Verify Money arithmetic, comparison and equality preserve integer cent values.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_money_arithmetic_preserves_integer_cents_002', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_money_arithmetic_preserves_integer_cents_002');
      let amount: Money = Money.ofYuan(12.34);
      let other: Money = new Money(234);
      expect(amount.cents()).assertEqual(1234);
      expect(amount.add(other).cents()).assertEqual(1468);
      expect(amount.subtract(other).cents()).assertEqual(1000);
      expect(other.multiply(0).cents()).assertEqual(0);
      expect(other.multiply(3).cents()).assertEqual(702);
      expect(amount.compareTo(other)).assertEqual(1);
      expect(other.compareTo(amount)).assertEqual(-1);
      expect(other.compareTo(new Money(234))).assertEqual(0);
      expect(amount.equals(new Money(1234))).assertTrue();
      expect(amount.equals(other)).assertFalse();
      let total: Money = Money.sum([new Money(100), new Money(250), Money.zero()]);
      expect(total.cents()).assertEqual(350);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0030
     * @tc.name      cross_module_invariant_money_percentage_and_zero_clamp_boundaries_003
     * @tc.desc      Verify percentage rounding, subtraction into debt and clampAtZero boundaries.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_money_percentage_and_zero_clamp_boundaries_003', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_money_percentage_and_zero_clamp_boundaries_003');
      let amount: Money = new Money(999);
      expect(amount.percentage(0).cents()).assertEqual(0);
      expect(amount.percentage(50).cents()).assertEqual(500);
      expect(amount.percentage(100).cents()).assertEqual(999);
      expect(new Money(-999).clampAtZero().cents()).assertEqual(0);
      expect(new Money(1).clampAtZero().cents()).assertEqual(1);
      let net: Money = new Money(1000).subtract(new Money(1500));
      expect(net.cents()).assertEqual(-500);
      expect(net.isNegative()).assertTrue();
      expect(net.clampAtZero().isZero()).assertTrue();
      expect(new Money(1000).subtract(new Money(1000)).isZero()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0040
     * @tc.name      cross_module_invariant_money_format_positive_negative_and_padding_004
     * @tc.desc      Verify Money.format renders currency symbol, sign and two digit cents consistently.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_money_format_positive_negative_and_padding_004', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_money_format_positive_negative_and_padding_004');
      expect(new Money(0).format()).assertEqual('¥0.00');
      expect(new Money(5).format()).assertEqual('¥0.05');
      expect(new Money(-5).format()).assertEqual('-¥0.05');
      expect(new Money(100).format()).assertEqual('¥1.00');
      expect(new Money(999).format()).assertEqual('¥9.99');
      expect(new Money(123456).format()).assertEqual('¥1234.56');
      expect(new Money(-123456).format()).assertEqual('-¥1234.56');
      expect(new Money(1).format()).assertEqual('¥0.01');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0050
     * @tc.name      cross_module_invariant_money_guard_clauses_reject_invalid_arguments_005
     * @tc.desc      Verify Money rejects negative multiplication, invalid percentages and non finite inputs.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_money_guard_clauses_reject_invalid_arguments_005', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_money_guard_clauses_reject_invalid_arguments_005');
      let amount: Money = new Money(100);
      expect(throwsSync(() => amount.multiply(-1))).assertTrue();
      expect(throwsSync(() => amount.percentage(-1))).assertTrue();
      expect(throwsSync(() => amount.percentage(101))).assertTrue();
      expect(throwsSync(() => new Money(Number.NaN))).assertTrue();
      expect(throwsSync(() => new Money(Number.POSITIVE_INFINITY))).assertTrue();
      expect(amount.cents()).assertEqual(100);
      expect(amount.multiply(1).cents()).assertEqual(100);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0060
     * @tc.name      cross_module_invariant_goods_predicates_keyword_matching_and_search_text_006
     * @tc.desc      Verify Goods stock, live room, price and keyword matching helpers handle boundaries.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_goods_predicates_keyword_matching_and_search_text_006', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_goods_predicates_keyword_matching_and_search_text_006');
      let goods: Goods = createGoods(42, 'Alpha Phone', 500000, 'phone', 'flagship info',
        'new_product', 0, 10, 5, 0);
      expect(goods.id).assertEqual(42);
      expect(goods.isInStock()).assertFalse();
      expect(goods.hasLiveRoom()).assertTrue();
      expect(goods.isExpensive()).assertTrue();
      expect(goods.matchesKeyword('  PHONE  ')).assertTrue();
      expect(goods.matchesKeyword('FLAGSHIP')).assertTrue();
      expect(goods.matchesKeyword('new_product')).assertTrue();
      expect(goods.matchesKeyword('')).assertFalse();
      expect(goods.matchesKeyword('   ')).assertFalse();
      expect(goods.matchesKeyword('tablet')).assertFalse();
      expect(goods.searchText()).assertEqual('alpha phone flagship info new_product phone');
      let cheap: Goods = createGoods(43, 'Beta Item', 499999, 'sport', 'info', 'label', 1, 0, 4, -1);
      expect(cheap.isInStock()).assertTrue();
      expect(cheap.hasLiveRoom()).assertFalse();
      expect(cheap.isExpensive()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0070
     * @tc.name      cross_module_invariant_catalog_empty_queries_and_unknown_lookup_007
     * @tc.desc      Verify an empty Catalog returns neutral values for every query helper.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_catalog_empty_queries_and_unknown_lookup_007', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_catalog_empty_queries_and_unknown_lookup_007');
      let empty: Catalog = new Catalog([]);
      expect(empty.isEmpty()).assertTrue();
      expect(empty.count()).assertEqual(0);
      expect(empty.all().length).assertEqual(0);
      expect(empty.ids().length).assertEqual(0);
      expect(empty.categories().length).assertEqual(0);
      expect(empty.byId(0) === undefined).assertTrue();
      expect(empty.indexOf(0)).assertEqual(-1);
      expect(empty.byCategory('phone').length).assertEqual(0);
      expect(empty.inPriceRange(0, 1000000).length).assertEqual(0);
      expect(empty.inStockOnly().length).assertEqual(0);
      expect(empty.sortedByPrice(true).length).assertEqual(0);
      expect(empty.sortedBySales().length).assertEqual(0);
      expect(empty.topRated(0).length).assertEqual(0);
      expect(empty.page(0, 5).length).assertEqual(0);
      expect(empty.pageCount(5)).assertEqual(0);
      expect(empty.cheapest() === undefined).assertTrue();
      expect(empty.mostExpensive() === undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0080
     * @tc.name      cross_module_invariant_catalog_paging_and_invalid_page_boundaries_008
     * @tc.desc      Verify catalog page slicing, page counts and invalid paging arguments.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_catalog_paging_and_invalid_page_boundaries_008', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_catalog_paging_and_invalid_page_boundaries_008');
      let catalog: Catalog = defaultCatalog();
      let firstPage: Goods[] = catalog.page(0, 5);
      expect(firstPage.length).assertEqual(5);
      expect(firstPage[0].id).assertEqual(0);
      expect(firstPage[4].id).assertEqual(4);
      let lastPage: Goods[] = catalog.page(3, 5);
      expect(lastPage.length).assertEqual(1);
      expect(lastPage[0].id).assertEqual(15);
      expect(catalog.page(4, 5).length).assertEqual(0);
      expect(catalog.page(-1, 5).length).assertEqual(0);
      expect(catalog.page(0, 0).length).assertEqual(0);
      expect(catalog.page(0, -2).length).assertEqual(0);
      expect(catalog.pageCount(5)).assertEqual(4);
      expect(catalog.pageCount(16)).assertEqual(1);
      expect(catalog.pageCount(15)).assertEqual(2);
      expect(catalog.pageCount(0)).assertEqual(0);
      expect(catalog.pageCount(-1)).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0090
     * @tc.name      cross_module_invariant_catalog_sorting_tie_breakers_and_extremes_009
     * @tc.desc      Verify price, sales sorting order ties by id and cheapest or most expensive lookup.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_catalog_sorting_tie_breakers_and_extremes_009', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_catalog_sorting_tie_breakers_and_extremes_009');
      let catalog: Catalog = defaultCatalog();
      let asc: Goods[] = catalog.sortedByPrice(true);
      let ascIds: number[] = [];
      for (let index: number = 0; index < asc.length; index++) {
        ascIds.push(asc[index].id);
      }
      expect(ascIds.join(',')).assertEqual('4,12,7,15,6,14,5,13,3,11,2,10,1,9,0,8');
      let desc: Goods[] = catalog.sortedByPrice(false);
      let descIds: number[] = [];
      for (let index: number = 0; index < desc.length; index++) {
        descIds.push(desc[index].id);
      }
      expect(descIds.join(',')).assertEqual('0,8,1,9,2,10,3,11,5,13,6,14,7,15,4,12');
      let sales: Goods[] = catalog.sortedBySales();
      let salesIds: number[] = [];
      for (let index: number = 0; index < sales.length; index++) {
        salesIds.push(sales[index].id);
      }
      expect(salesIds.join(',')).assertEqual('4,12,6,14,3,11,0,8,1,9,2,10,7,15,5,13');
      let cheapest: Goods | undefined = catalog.cheapest();
      let priciest: Goods | undefined = catalog.mostExpensive();
      expect(cheapest !== undefined).assertTrue();
      expect(priciest !== undefined).assertTrue();
      if (cheapest !== undefined) {
        expect(cheapest.id).assertEqual(4);
      }
      if (priciest !== undefined) {
        expect(priciest.id).assertEqual(0);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0120
     * @tc.name      cross_module_invariant_search_ranking_and_tie_stability_012
     * @tc.desc      Verify SearchEngine rank scoring keeps stable catalogue order for equal scores.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_search_ranking_and_tie_stability_012', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_search_ranking_and_tie_stability_012');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      let fresh: Goods[] = engine.search('new');
      expect(fresh.length).assertEqual(6);
      expect(fresh[0].id).assertEqual(0);
      expect(fresh[1].id).assertEqual(2);
      expect(fresh[2].id).assertEqual(5);
      expect(fresh[3].id).assertEqual(8);
      expect(fresh[4].id).assertEqual(10);
      expect(fresh[5].id).assertEqual(13);
      let wireless: Goods[] = engine.search('wireless');
      expect(wireless.length).assertEqual(2);
      expect(wireless[0].id).assertEqual(6);
      expect(wireless[1].id).assertEqual(14);
      let kitchen: Goods[] = engine.search('kitchen');
      expect(kitchen.length).assertEqual(2);
      expect(kitchen[0].id).assertEqual(5);
      expect(kitchen[1].id).assertEqual(13);
      let watch: Goods[] = engine.search('watch');
      expect(watch.length).assertEqual(2);
      expect(watch[0].id).assertEqual(2);
      expect(watch[1].id).assertEqual(10);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0130
     * @tc.name      cross_module_invariant_search_suggest_limits_order_and_blank_prefixes_013
     * @tc.desc      Verify SearchEngine.suggest deduplicates titles, sorts alphabetically and honours limit.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_search_suggest_limits_order_and_blank_prefixes_013', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_search_suggest_limits_order_and_blank_prefixes_013');
      let engine: SearchEngine = new SearchEngine(defaultCatalog());
      let suggestions: string[] = engine.suggest('phone');
      expect(suggestions.length).assertEqual(2);
      expect(suggestions[0]).assertEqual('Harmony Phone One');
      expect(suggestions[1]).assertEqual('Harmony Phone Two');
      let limited: string[] = engine.suggest('harmony', 1);
      expect(limited.length).assertEqual(1);
      expect(limited[0]).assertEqual('Harmony Phone One');
      expect(engine.suggest('harmony', 0).length).assertEqual(0);
      expect(engine.suggest('harmony', -1).length).assertEqual(0);
      expect(engine.suggest('   ', 5).length).assertEqual(0);
      expect(engine.suggest('zzz').length).assertEqual(0);
      let watch: string[] = engine.suggest('watch');
      expect(watch.length).assertEqual(1);
      expect(watch[0]).assertEqual('Smart Watch Pro');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0150
     * @tc.name      cross_module_invariant_product_filter_boundary_values_and_keyword_trimming_015
     * @tc.desc      Verify ProductFilter inclusive bounds, trimmed keywords and empty input arrays.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_product_filter_boundary_values_and_keyword_trimming_015', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_product_filter_boundary_values_and_keyword_trimming_015');
      let catalog: Catalog = defaultCatalog();
      let allFilter: ProductFilter = new ProductFilter();
      expect(allFilter.apply(catalog.all()).length).assertEqual(16);
      let exact: ProductFilter = new ProductFilter('', 8900, 8900, '', false);
      let exactMatches: Goods[] = exact.apply(catalog.all());
      expect(exactMatches.length).assertEqual(2);
      expect(exactMatches[0].id).assertEqual(4);
      expect(exactMatches[1].id).assertEqual(12);
      let trimmed: ProductFilter = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, '  PHONE  ', false);
      let trimmedMatches: Goods[] = trimmed.apply(catalog.all());
      expect(trimmedMatches.length).assertEqual(6);
      expect(trimmedMatches[0].id).assertEqual(0);
      expect(trimmedMatches[1].id).assertEqual(1);
      expect(trimmedMatches[2].id).assertEqual(6);
      expect(trimmedMatches[3].id).assertEqual(8);
      expect(trimmedMatches[4].id).assertEqual(9);
      expect(trimmedMatches[5].id).assertEqual(14);
      let conflicting: ProductFilter = new ProductFilter('phone', 0, Number.MAX_SAFE_INTEGER, 'watch', true);
      expect(conflicting.apply(catalog.all()).length).assertEqual(0);
      expect(allFilter.apply([]).length).assertEqual(0);
      let stockOnly: ProductFilter = new ProductFilter('', 0, Number.MAX_SAFE_INTEGER, '', true);
      expect(stockOnly.apply(catalog.all()).length).assertEqual(14);
      let below: ProductFilter = new ProductFilter('food', 0, 8000, '', false);
      expect(below.apply(catalog.all()).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0160
     * @tc.name      cross_module_invariant_cart_add_stock_and_quantity_clamps_016
     * @tc.desc      Verify Cart.add clamps quantities by available stock and maximum cart quantity.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_add_stock_and_quantity_clamps_016', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_add_stock_and_quantity_clamps_016');
      let cart: Cart = new Cart();
      expect(cart.add(1, 1000, 150, 80)).assertEqual(80);
      expect(cart.quantityOf(1)).assertEqual(80);
      expect(cart.add(1, 1000, 50, 80)).assertEqual(80);
      expect(cart.add(2, 2000, 150, 200)).assertEqual(99);
      expect(cart.quantityOf(2)).assertEqual(99);
      expect(cart.add(3, 3000, 5, 0)).assertEqual(0);
      expect(cart.contains(3)).assertFalse();
      expect(cart.add(4, 4000, 0, 10)).assertEqual(0);
      expect(cart.contains(4)).assertFalse();
      expect(cart.distinctCount()).assertEqual(2);
      expect(cart.totalQuantity()).assertEqual(179);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0190
     * @tc.name      cross_module_invariant_cart_increase_decrease_and_stock_caps_019
     * @tc.desc      Verify increase and decrease respect stock caps and remove lines that reach zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_increase_decrease_and_stock_caps_019', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_increase_decrease_and_stock_caps_019');
      let cart: Cart = new Cart();
      expect(cart.add(1, 1000, 2, 5)).assertEqual(2);
      expect(cart.increase(1, 10, 5)).assertEqual(5);
      expect(cart.quantityOf(1)).assertEqual(5);
      expect(cart.decrease(1, 2, 5)).assertEqual(3);
      expect(cart.quantityOf(1)).assertEqual(3);
      expect(cart.decrease(1, 10, 5)).assertEqual(0);
      expect(cart.contains(1)).assertFalse();
      expect(cart.add(2, 2000, 1, 200)).assertEqual(1);
      expect(cart.increase(2, 500, 200)).assertEqual(99);
      expect(cart.quantityOf(2)).assertEqual(99);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0210
     * @tc.name      cross_module_invariant_cart_selection_operations_and_unknown_ids_021
     * @tc.desc      Verify selecting, toggling and bulk selection handle known and unknown goods ids.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_selection_operations_and_unknown_ids_021', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_selection_operations_and_unknown_ids_021');
      let cart: Cart = cartWith([cartLine(1, 1000, 2, true), cartLine(2, 2000, 3, false),
        cartLine(3, 3000, 1, true)]);
      expect(cart.setSelected(9, true)).assertFalse();
      expect(cart.toggleSelected(9)).assertFalse();
      expect(cart.setSelected(2, false)).assertTrue();
      expect(cart.toggleSelected(2)).assertTrue();
      expect(cart.quantityOf(2)).assertEqual(3);
      let line2: CartLine | undefined = cart.lineAt(1);
      expect(line2 !== undefined).assertTrue();
      if (line2 !== undefined) {
        expect(line2.selected).assertTrue();
      }
      expect(cart.isAllSelected()).assertTrue();
      cart.setAllSelected(false);
      expect(cart.isAllSelected()).assertFalse();
      expect(cart.selectedLines().length).assertEqual(0);
      expect(cart.selectedQuantity()).assertEqual(0);
      expect(cart.subtotal().cents()).assertEqual(0);
      expect(cart.allLinesSubtotal().cents()).assertEqual(11000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0230
     * @tc.name      cross_module_invariant_cart_totals_selected_versus_all_lines_023
     * @tc.desc      Verify selected subtotal, all line subtotal and coupon payable calculations diverge correctly.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_totals_selected_versus_all_lines_023', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_totals_selected_versus_all_lines_023');
      let cart: Cart = cartWith([cartLine(0, 499900, 1, true), cartLine(2, 129900, 2, false),
        cartLine(4, 8900, 3, true), cartLine(6, 19900, 1, false)]);
      expect(cart.totalQuantity()).assertEqual(7);
      expect(cart.selectedQuantity()).assertEqual(4);
      expect(cart.subtotal().cents()).assertEqual(526600);
      expect(cart.allLinesSubtotal().cents()).assertEqual(806300);
      let book: CouponBook = defaultCouponBook();
      expect(cart.totalWithCoupon(book).cents()).assertEqual(5000);
      expect(cart.payable(book).cents()).assertEqual(521600);
      cart.setSelected(0, false);
      expect(cart.subtotal().cents()).assertEqual(26700);
      expect(cart.totalWithCoupon(book).cents()).assertEqual(1000);
      expect(cart.payable(book).cents()).assertEqual(25700);
      expect(cart.allLinesSubtotal().cents()).assertEqual(806300);
      let empty: Cart = new Cart();
      expect(empty.subtotal().cents()).assertEqual(0);
      expect(empty.payable(book).cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0240
     * @tc.name      cross_module_invariant_cart_payable_coupon_floor_and_empty_book_024
     * @tc.desc      Verify payable clamps coupon over-discount at zero and empty books give no discount.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_payable_coupon_floor_and_empty_book_024', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_payable_coupon_floor_and_empty_book_024');
      let cart: Cart = cartWith([cartLine(1, 5000, 1, true)]);
      let book: CouponBook = defaultCouponBook();
      expect(cart.subtotal().cents()).assertEqual(5000);
      let applicable: Coupon[] = book.applicable(cart.subtotal());
      expect(applicable.length).assertEqual(1);
      expect(applicable[0].id).assertEqual('C0');
      expect(cart.totalWithCoupon(book).cents()).assertEqual(100);
      expect(cart.payable(book).cents()).assertEqual(4900);
      let huge: CouponBook = new CouponBook([new Coupon('HUGE', 'huge', 0, 999999)]);
      expect(cart.payable(huge).cents()).assertEqual(0);
      expect(cart.subtotal().subtract(cart.totalWithCoupon(huge)).clampAtZero().cents()).assertEqual(0);
      let emptyBook: CouponBook = emptyCouponBook();
      expect(cart.totalWithCoupon(emptyBook).cents()).assertEqual(0);
      expect(cart.payable(emptyBook).cents()).assertEqual(5000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0250
     * @tc.name      cross_module_invariant_cart_snapshot_and_restore_isolation_025
     * @tc.desc      Verify snapshots capture copies and restoring isolates the restored cart from later edits.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_snapshot_and_restore_isolation_025', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_snapshot_and_restore_isolation_025');
      let cart: Cart = cartWith([cartLine(1, 1000, 2, true), cartLine(2, 2000, 1, false)]);
      let snapshot: CartSnapshot = cart.snapshot();
      expect(snapshot.lines.length).assertEqual(2);
      expect(snapshot.lines[0].quantity).assertEqual(2);
      cart.setQuantity(1, 5, 10);
      cart.setSelected(2, true);
      cart.remove(2);
      expect(snapshot.lines.length).assertEqual(2);
      expect(snapshot.lines[0].quantity).assertEqual(2);
      expect(snapshot.lines[0].selected).assertTrue();
      expect(snapshot.lines[1].quantity).assertEqual(1);
      expect(snapshot.lines[1].selected).assertFalse();
      let restored: Cart = Cart.restore(snapshot);
      expect(restored.quantityOf(1)).assertEqual(2);
      expect(restored.quantityOf(2)).assertEqual(1);
      expect(restored.subtotal().cents()).assertEqual(2000);
      restored.setSelected(1, false);
      restored.remove(1);
      expect(restored.quantityOf(1)).assertEqual(0);
      expect(snapshot.lines[0].quantity).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0270
     * @tc.name      cross_module_invariant_cart_merge_clamps_quantities_and_keeps_existing_flags_027
     * @tc.desc      Verify merging carts clamps combined quantities and preserves flags for existing lines.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_cart_merge_clamps_quantities_and_keeps_existing_flags_027', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cart_merge_clamps_quantities_and_keeps_existing_flags_027');
      let left: Cart = cartWith([cartLine(1, 1000, 5, true), cartLine(2, 2000, 2, false)]);
      let right: Cart = cartWith([cartLine(1, 1000, 98, false), cartLine(2, 2000, 1, true),
        cartLine(3, 3000, 4, true)]);
      left.merge(right);
      expect(left.quantityOf(1)).assertEqual(99);
      expect(left.quantityOf(2)).assertEqual(3);
      expect(left.quantityOf(3)).assertEqual(4);
      expect(left.distinctCount()).assertEqual(3);
      expect(left.totalQuantity()).assertEqual(106);
      let line1: CartLine | undefined = left.lineAt(0);
      let line2: CartLine | undefined = left.lineAt(1);
      let line3: CartLine | undefined = left.lineAt(2);
      expect(line1 !== undefined).assertTrue();
      expect(line2 !== undefined).assertTrue();
      expect(line3 !== undefined).assertTrue();
      if (line1 !== undefined) {
        expect(line1.selected).assertTrue();
      }
      if (line2 !== undefined) {
        expect(line2.selected).assertFalse();
      }
      if (line3 !== undefined) {
        expect(line3.selected).assertTrue();
      }
      expect(right.quantityOf(1)).assertEqual(98);
      expect(right.distinctCount()).assertEqual(3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0290
     * @tc.name      cross_module_invariant_coupon_threshold_and_apply_boundaries_029
     * @tc.desc      Verify Coupon usability at threshold and discount clamping at low subtotal values.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_coupon_threshold_and_apply_boundaries_029', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_coupon_threshold_and_apply_boundaries_029');
      let coupon: Coupon = new Coupon('T', 'threshold', 1000, 500);
      expect(coupon.isUsableFor(999)).assertFalse();
      expect(coupon.isUsableFor(1000)).assertTrue();
      expect(coupon.isUsableFor(1001)).assertTrue();
      expect(coupon.apply(new Money(999)).cents()).assertEqual(499);
      expect(coupon.apply(new Money(1000)).cents()).assertEqual(500);
      expect(coupon.apply(new Money(500)).cents()).assertEqual(0);
      expect(coupon.apply(new Money(400)).cents()).assertEqual(0);
      expect(coupon.apply(new Money(0)).cents()).assertEqual(0);
      let free: Coupon = new Coupon('F', 'free', 0, 1000000);
      expect(free.isUsableFor(0)).assertTrue();
      expect(free.apply(new Money(0)).cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0300
     * @tc.name      cross_module_invariant_coupon_book_best_tie_breaking_and_strict_books_030
     * @tc.desc      Verify CouponBook selects the first best coupon and handles unusable coupons cleanly.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_coupon_book_best_tie_breaking_and_strict_books_030', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_coupon_book_best_tie_breaking_and_strict_books_030');
      let first: Coupon = new Coupon('A', 'a', 0, 300);
      let second: Coupon = new Coupon('B', 'b', 0, 500);
      let third: Coupon = new Coupon('C', 'c', 0, 500);
      let book: CouponBook = new CouponBook([first, second, third]);
      expect(book.size()).assertEqual(3);
      expect(book.all().length).assertEqual(3);
      let best: Coupon | undefined = book.best(new Money(1000));
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual('B');
      }
      expect(book.bestDiscount(new Money(1000)).cents()).assertEqual(500);
      expect(book.payable(new Money(1000)).cents()).assertEqual(500);
      expect(book.payable(new Money(400)).cents()).assertEqual(0);
      let strict: CouponBook = new CouponBook([new Coupon('T', 't', 1000, 300)]);
      expect(strict.applicable(new Money(999)).length).assertEqual(0);
      expect(strict.best(new Money(999)) === undefined).assertTrue();
      expect(strict.bestDiscount(new Money(999)).cents()).assertEqual(0);
      expect(strict.payable(new Money(999)).cents()).assertEqual(999);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0310
     * @tc.name      cross_module_invariant_order_constructor_copies_lines_and_totals_031
     * @tc.desc      Verify Order copies source lines and computes quantity and total independently.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_constructor_copies_lines_and_totals_031', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_constructor_copies_lines_and_totals_031');
      let sourceLines: CartLine[] = [cartLine(1, 1000, 2, true), cartLine(2, 2000, 3, false)];
      let order: Order = new Order(101, sourceLines, OrderState.OBLIGATION, 500);
      sourceLines[0].quantity = 9;
      sourceLines.push(cartLine(3, 3000, 1, true));
      expect(order.lines.length).assertEqual(2);
      expect(order.quantity()).assertEqual(5);
      expect(order.total().cents()).assertEqual(8000);
      expect(order.id).assertEqual(101);
      expect(order.createdAt).assertEqual(500);
      expect(order.state).assertEqual(OrderState.OBLIGATION);
      let empty: Order = new Order(102, [], OrderState.COMPLETED, 0);
      expect(empty.lines.length).assertEqual(0);
      expect(empty.quantity()).assertEqual(0);
      expect(empty.total().cents()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0330
     * @tc.name      cross_module_invariant_order_state_labels_for_every_state_033
     * @tc.desc      Verify Order.stateLabel maps every OrderState value to the expected tab label.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_state_labels_for_every_state_033', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_state_labels_for_every_state_033');
      let states: OrderState[] = [OrderState.OBLIGATION, OrderState.WAIT_DELIVERY,
        OrderState.WAIT_RECEIVE, OrderState.WAIT_EVALUATE, OrderState.REFUND,
        OrderState.COMPLETED, OrderState.CANCELLED];
      let labels: string[] = ['obligation', 'wait_delivery', 'wait_receive', 'wait_evaluate',
        'refund', 'completed', 'cancelled'];
      for (let index: number = 0; index < states.length; index++) {
        let order: Order = new Order(index, orderLines(0, 1000, 1), states[index], index);
        expect(order.stateLabel()).assertEqual(labels[index]);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0340
     * @tc.name      cross_module_invariant_order_advance_happy_path_and_terminal_guard_034
     * @tc.desc      Verify advancing an obligation order visits the complete happy path once.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_advance_happy_path_and_terminal_guard_034', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_advance_happy_path_and_terminal_guard_034');
      let order: Order = new Order(1, orderLines(0, 1000, 1));
      expect(order.state).assertEqual(OrderState.OBLIGATION);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_DELIVERY);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_RECEIVE);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.WAIT_EVALUATE);
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.COMPLETED);
      expect(order.advance()).assertFalse();
      expect(order.state).assertEqual(OrderState.COMPLETED);
      expect(order.stateLabel()).assertEqual('completed');
      expect(order.isFinal()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0360
     * @tc.name      cross_module_invariant_order_cancel_transitions_and_idempotence_036
     * @tc.desc      Verify cancel is allowed only before shipment and cannot be repeated.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_cancel_transitions_and_idempotence_036', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_cancel_transitions_and_idempotence_036');
      let obligation: Order = new Order(1, orderLines(0, 1000, 1));
      expect(obligation.cancel()).assertTrue();
      expect(obligation.state).assertEqual(OrderState.CANCELLED);
      expect(obligation.cancel()).assertFalse();
      let delivery: Order = new Order(2, orderLines(0, 1000, 1), OrderState.WAIT_DELIVERY, 0);
      expect(delivery.cancel()).assertTrue();
      expect(delivery.state).assertEqual(OrderState.CANCELLED);
      let receive: Order = new Order(3, orderLines(0, 1000, 1), OrderState.WAIT_RECEIVE, 0);
      expect(receive.cancel()).assertFalse();
      expect(receive.state).assertEqual(OrderState.WAIT_RECEIVE);
      let evaluate: Order = new Order(4, orderLines(0, 1000, 1), OrderState.WAIT_EVALUATE, 0);
      expect(evaluate.cancel()).assertFalse();
      expect(evaluate.state).assertEqual(OrderState.WAIT_EVALUATE);
      let refund: Order = new Order(5, orderLines(0, 1000, 1), OrderState.REFUND, 0);
      expect(refund.cancel()).assertFalse();
      expect(refund.state).assertEqual(OrderState.REFUND);
      let completed: Order = new Order(6, orderLines(0, 1000, 1), OrderState.COMPLETED, 0);
      expect(completed.cancel()).assertFalse();
      expect(completed.state).assertEqual(OrderState.COMPLETED);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0370
     * @tc.name      cross_module_invariant_order_refund_transitions_and_idempotence_037
     * @tc.desc      Verify refund is allowed only after receipt and before evaluation completion.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_refund_transitions_and_idempotence_037', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_refund_transitions_and_idempotence_037');
      let receive: Order = new Order(1, orderLines(0, 1000, 1), OrderState.WAIT_RECEIVE, 0);
      expect(receive.refund()).assertTrue();
      expect(receive.state).assertEqual(OrderState.REFUND);
      expect(receive.refund()).assertFalse();
      let evaluate: Order = new Order(2, orderLines(0, 1000, 1), OrderState.WAIT_EVALUATE, 0);
      expect(evaluate.refund()).assertTrue();
      expect(evaluate.state).assertEqual(OrderState.REFUND);
      let obligation: Order = new Order(3, orderLines(0, 1000, 1));
      expect(obligation.refund()).assertFalse();
      expect(obligation.state).assertEqual(OrderState.OBLIGATION);
      let delivery: Order = new Order(4, orderLines(0, 1000, 1), OrderState.WAIT_DELIVERY, 0);
      expect(delivery.refund()).assertFalse();
      expect(delivery.state).assertEqual(OrderState.WAIT_DELIVERY);
      let completed: Order = new Order(5, orderLines(0, 1000, 1), OrderState.COMPLETED, 0);
      expect(completed.refund()).assertFalse();
      expect(completed.state).assertEqual(OrderState.COMPLETED);
      let cancelled: Order = new Order(6, orderLines(0, 1000, 1), OrderState.CANCELLED, 0);
      expect(cancelled.refund()).assertFalse();
      expect(cancelled.state).assertEqual(OrderState.CANCELLED);
      let refunded: Order = new Order(7, orderLines(0, 1000, 1), OrderState.REFUND, 0);
      expect(refunded.refund()).assertFalse();
      expect(refunded.state).assertEqual(OrderState.REFUND);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0380
     * @tc.name      cross_module_invariant_order_center_empty_state_038
     * @tc.desc      Verify an empty OrderCenter returns zero counts, zero spent and undefined latest.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_center_empty_state_038', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_center_empty_state_038');
      let center: OrderCenter = new OrderCenter([]);
      expect(center.all().length).assertEqual(0);
      expect(center.size()).assertEqual(0);
      expect(center.latest() === undefined).assertTrue();
      expect(center.spent().cents()).assertEqual(0);
      let counts: OrderCounts = center.counts();
      expect(counts.obligation).assertEqual(0);
      expect(counts.waitDelivery).assertEqual(0);
      expect(counts.waitReceive).assertEqual(0);
      expect(counts.waitEvaluate).assertEqual(0);
      expect(counts.refund).assertEqual(0);
      expect(counts.completed).assertEqual(0);
      expect(counts.cancelled).assertEqual(0);
      expect(counts.total).assertEqual(0);
      let states: OrderState[] = [OrderState.OBLIGATION, OrderState.WAIT_DELIVERY,
        OrderState.WAIT_RECEIVE, OrderState.WAIT_EVALUATE, OrderState.REFUND,
        OrderState.COMPLETED, OrderState.CANCELLED];
      for (let index: number = 0; index < states.length; index++) {
        expect(center.byState(states[index]).length).assertEqual(0);
      }
      expect(center.sortedByCreatedAt(true).length).assertEqual(0);
      expect(center.sortedByCreatedAt(false).length).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0390
     * @tc.name      cross_module_invariant_order_center_counts_every_state_039
     * @tc.desc      Verify OrderCenter.counts tallies each state and total orders accurately.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_center_counts_every_state_039', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_center_counts_every_state_039');
      let orders: Order[] = [
        new Order(0, orderLines(0, 1000, 1), OrderState.OBLIGATION, 10),
        new Order(1, orderLines(0, 1000, 1), OrderState.OBLIGATION, 20),
        new Order(2, orderLines(0, 1000, 1), OrderState.WAIT_DELIVERY, 30),
        new Order(3, orderLines(0, 1000, 1), OrderState.WAIT_RECEIVE, 40),
        new Order(4, orderLines(0, 1000, 1), OrderState.WAIT_EVALUATE, 50),
        new Order(5, orderLines(0, 1000, 1), OrderState.REFUND, 60),
        new Order(6, orderLines(0, 1000, 1), OrderState.COMPLETED, 70),
        new Order(7, orderLines(0, 1000, 1), OrderState.CANCELLED, 80)
      ];
      let center: OrderCenter = new OrderCenter(orders);
      expect(center.size()).assertEqual(8);
      expect(center.all().length).assertEqual(8);
      let counts: OrderCounts = center.counts();
      expect(counts.obligation).assertEqual(2);
      expect(counts.waitDelivery).assertEqual(1);
      expect(counts.waitReceive).assertEqual(1);
      expect(counts.waitEvaluate).assertEqual(1);
      expect(counts.refund).assertEqual(1);
      expect(counts.completed).assertEqual(1);
      expect(counts.cancelled).assertEqual(1);
      expect(counts.total).assertEqual(8);
      expect(center.byState(OrderState.OBLIGATION).length).assertEqual(2);
      expect(center.byState(OrderState.CANCELLED).length).assertEqual(1);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0400
     * @tc.name      cross_module_invariant_order_center_spent_excludes_cancelled_and_refund_040
     * @tc.desc      Verify OrderCenter.spent sums every non cancelled and non refunded order total.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_order_center_spent_excludes_cancelled_and_refund_040', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_center_spent_excludes_cancelled_and_refund_040');
      let orders: Order[] = [
        new Order(0, orderLines(0, 1000, 1), OrderState.OBLIGATION, 10),
        new Order(1, orderLines(0, 1000, 1), OrderState.WAIT_DELIVERY, 20),
        new Order(2, orderLines(0, 1000, 1), OrderState.WAIT_RECEIVE, 30),
        new Order(3, orderLines(0, 1000, 1), OrderState.WAIT_EVALUATE, 40),
        new Order(4, orderLines(0, 1000, 1), OrderState.REFUND, 50),
        new Order(5, orderLines(0, 1000, 1), OrderState.COMPLETED, 60),
        new Order(6, orderLines(0, 1000, 1), OrderState.CANCELLED, 70)
      ];
      let center: OrderCenter = new OrderCenter(orders);
      expect(center.spent().cents()).assertEqual(5000);
      expect(center.spent().format()).assertEqual('¥50.00');
      expect(center.counts().total).assertEqual(7);
      expect(center.counts().refund).assertEqual(1);
      expect(center.counts().cancelled).assertEqual(1);
      expect(center.size()).assertEqual(7);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0410
     * @tc.name      cross_module_invariant_order_center_latest_tie_and_sort_stability_041
     * @tc.desc      Verify latest and createdAt sorting keep stable order when timestamps tie.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_order_center_latest_tie_and_sort_stability_041', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_order_center_latest_tie_and_sort_stability_041');
      let orders: Order[] = [
        new Order(0, orderLines(0, 1000, 1), OrderState.OBLIGATION, 10),
        new Order(1, orderLines(1, 1000, 1), OrderState.WAIT_DELIVERY, 30),
        new Order(2, orderLines(2, 1000, 1), OrderState.WAIT_DELIVERY, 30),
        new Order(3, orderLines(3, 1000, 1), OrderState.COMPLETED, 20)
      ];
      let center: OrderCenter = new OrderCenter(orders);
      let latest: Order | undefined = center.latest();
      expect(latest !== undefined).assertTrue();
      if (latest !== undefined) {
        expect(latest.id).assertEqual(1);
      }
      let desc: Order[] = center.sortedByCreatedAt(true);
      let descIds: number[] = [];
      for (let index: number = 0; index < desc.length; index++) {
        descIds.push(desc[index].id);
      }
      expect(descIds.join(',')).assertEqual('1,2,3,0');
      let asc: Order[] = center.sortedByCreatedAt(false);
      let ascIds: number[] = [];
      for (let index: number = 0; index < asc.length; index++) {
        ascIds.push(asc[index].id);
      }
      expect(ascIds.join(',')).assertEqual('0,3,1,2');
      expect(center.all()[0].id).assertEqual(0);
      expect(center.all()[1].id).assertEqual(1);
      let tied: OrderCenter = new OrderCenter([
        new Order(8, orderLines(0, 1000, 1), OrderState.OBLIGATION, 5),
        new Order(9, orderLines(0, 1000, 1), OrderState.OBLIGATION, 5)
      ]);
      let tiedLatest: Order | undefined = tied.latest();
      expect(tiedLatest !== undefined).assertTrue();
      if (tiedLatest !== undefined) {
        expect(tiedLatest.id).assertEqual(8);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0430
     * @tc.name      cross_module_invariant_comment_positive_boundary_and_masked_user_043
     * @tc.desc      Verify Comment positivity boundary and user masking for short and long identities.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_comment_positive_boundary_and_masked_user_043', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_comment_positive_boundary_and_masked_user_043');
      let low: Comment = new Comment('12345678', 'short', 3);
      expect(low.isPositive()).assertFalse();
      expect(low.stars).assertEqual(3);
      let high: Comment = new Comment('18800001765', 'good', 4);
      expect(high.isPositive()).assertTrue();
      expect(high.maskedUser()).assertEqual('188****1765');
      expect(new Comment('1234567', 't', 5).maskedUser()).assertEqual('1234567');
      expect(new Comment('12345678', 't', 5).maskedUser()).assertEqual('123****5678');
      expect(new Comment('abc', 't', 5).maskedUser()).assertEqual('abc');
      expect(new Comment('u', 't').stars).assertEqual(5);
      expect(new Comment('u', 't', 0).isPositive()).assertFalse();
      expect(new Comment('u', 't', 5).isPositive()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0440
     * @tc.name      cross_module_invariant_detail_model_fixture_summary_metrics_044
     * @tc.desc      Verify DetailModel fixture counts, positivity rate and average star calculations.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_detail_model_fixture_summary_metrics_044', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_detail_model_fixture_summary_metrics_044');
      let detail: DetailModel = detailFor(0);
      expect(detail.goods.id).assertEqual(0);
      expect(detail.goods.title).assertEqual('Harmony Phone One');
      expect(detail.imageCount()).assertEqual(4);
      expect(detail.commentCount()).assertEqual(10);
      expect(detail.positiveCount()).assertEqual(6);
      expect(detail.positiveRate()).assertEqual(60);
      expect(detail.averageStars()).assertEqual(3.7);
      expect(detail.selectedChoice).assertEqual(0);
      expect(detail.choiceName()).assertEqual('black');
      expect(detail.choices.length).assertEqual(3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0450
     * @tc.name      cross_module_invariant_detail_model_empty_collections_boundaries_045
     * @tc.desc      Verify DetailModel handles empty images, comments and choices without invalid indexing.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_detail_model_empty_collections_boundaries_045', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_detail_model_empty_collections_boundaries_045');
      let goods: Goods = createGoods(1, 'Solo', 1000);
      let detail: DetailModel = new DetailModel(goods, [], [], []);
      expect(detail.imageCount()).assertEqual(0);
      expect(detail.commentCount()).assertEqual(0);
      expect(detail.positiveCount()).assertEqual(0);
      expect(detail.positiveRate()).assertEqual(0);
      expect(detail.averageStars()).assertEqual(0);
      expect(detail.selectedChoice).assertEqual(-1);
      expect(detail.choiceName()).assertEqual('');
      expect(detail.selectChoice(0)).assertFalse();
      expect(detail.selectChoice(-1)).assertFalse();
      expect(detail.selectedChoice).assertEqual(-1);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0460
     * @tc.name      cross_module_invariant_detail_model_choice_selection_boundaries_046
     * @tc.desc      Verify DetailModel rejects invalid choice indices and keeps the last valid selection.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_detail_model_choice_selection_boundaries_046', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_detail_model_choice_selection_boundaries_046');
      let detail: DetailModel = detailFor(1);
      expect(detail.selectedChoice).assertEqual(0);
      expect(detail.choiceName()).assertEqual('black');
      expect(detail.selectChoice(-1)).assertFalse();
      expect(detail.selectChoice(3)).assertFalse();
      expect(detail.selectChoice(2)).assertTrue();
      expect(detail.choiceName()).assertEqual('blue');
      expect(detail.selectedChoice).assertEqual(2);
      expect(detail.selectChoice(1)).assertTrue();
      expect(detail.choiceName()).assertEqual('silver');
      expect(detail.selectedChoice).assertEqual(1);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0480
     * @tc.name      cross_module_invariant_valuation_discount_boundaries_048
     * @tc.desc      Verify Valuation final price, saved amount and discounted flag at boundary percentages.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_valuation_discount_boundaries_048', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_valuation_discount_boundaries_048');
      let none: Valuation = new Valuation(new Money(1000), 0);
      expect(none.finalPrice().cents()).assertEqual(1000);
      expect(none.saved().cents()).assertEqual(0);
      expect(none.isDiscounted()).assertFalse();
      let quarter: Valuation = new Valuation(new Money(1000), 25);
      expect(quarter.finalPrice().cents()).assertEqual(750);
      expect(quarter.saved().cents()).assertEqual(250);
      expect(quarter.isDiscounted()).assertTrue();
      let free: Valuation = new Valuation(new Money(1000), 100);
      expect(free.finalPrice().cents()).assertEqual(0);
      expect(free.saved().cents()).assertEqual(1000);
      expect(free.isDiscounted()).assertTrue();
      let over: Valuation = new Valuation(new Money(1000), 150);
      expect(over.finalPrice().cents()).assertEqual(0);
      expect(over.saved().cents()).assertEqual(1000);
      expect(over.isDiscounted()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0490
     * @tc.name      cross_module_invariant_valuation_rounding_conservation_049
     * @tc.desc      Verify Valuation rounds final price and saved amount so they always sum to original.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_valuation_rounding_conservation_049', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_valuation_rounding_conservation_049');
      let half: Valuation = new Valuation(new Money(999), 50);
      expect(half.finalPrice().cents()).assertEqual(500);
      expect(half.saved().cents()).assertEqual(499);
      expect(half.finalPrice().add(half.saved()).cents()).assertEqual(999);
      let one: Valuation = new Valuation(new Money(1), 50);
      expect(one.finalPrice().cents()).assertEqual(1);
      expect(one.saved().cents()).assertEqual(0);
      let tiny: Valuation = new Valuation(new Money(101), 99);
      expect(tiny.finalPrice().cents()).assertEqual(1);
      expect(tiny.saved().cents()).assertEqual(100);
      let round: Valuation = new Valuation(new Money(199), 50);
      expect(round.finalPrice().cents()).assertEqual(100);
      expect(round.saved().cents()).assertEqual(99);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0500
     * @tc.name      cross_module_invariant_live_center_fixture_filters_and_viewers_050
     * @tc.desc      Verify LiveCenter fixture counts, live filtering, viewer totals and goods lookups.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_live_center_fixture_filters_and_viewers_050', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_live_center_fixture_filters_and_viewers_050');
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      expect(center.all().length).assertEqual(5);
      let live: LiveRoom[] = center.liveRooms();
      expect(live.length).assertEqual(4);
      expect(live[0].id).assertEqual(0);
      expect(live[1].id).assertEqual(1);
      expect(live[2].id).assertEqual(2);
      expect(live[3].id).assertEqual(4);
      expect(center.totalViewers()).assertEqual(26895);
      let goods0: LiveRoom | undefined = center.byGoods(0);
      expect(goods0 !== undefined).assertTrue();
      if (goods0 !== undefined) {
        expect(goods0.id).assertEqual(0);
      }
      let goods5: LiveRoom | undefined = center.byGoods(5);
      expect(goods5 !== undefined).assertTrue();
      if (goods5 !== undefined) {
        expect(goods5.id).assertEqual(3);
        expect(goods5.live).assertFalse();
      }
      expect(center.byGoods(99) === undefined).assertTrue();
      let watched: LiveRoom | undefined = center.mostWatched();
      expect(watched !== undefined).assertTrue();
      if (watched !== undefined) {
        expect(watched.id).assertEqual(3);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0510
     * @tc.name      cross_module_invariant_live_center_empty_and_viewer_text_thresholds_051
     * @tc.desc      Verify empty LiveCenter behavior and LiveRoom.viewersText threshold formatting.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_live_center_empty_and_viewer_text_thresholds_051', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_live_center_empty_and_viewer_text_thresholds_051');
      let empty: LiveCenter = new LiveCenter([]);
      expect(empty.all().length).assertEqual(0);
      expect(empty.liveRooms().length).assertEqual(0);
      expect(empty.totalViewers()).assertEqual(0);
      expect(empty.byGoods(0) === undefined).assertTrue();
      expect(empty.mostWatched() === undefined).assertTrue();
      expect(new LiveRoom(1, 'a', 'x', 0, 0, true).viewersText()).assertEqual('0');
      expect(new LiveRoom(2, 'a', 'x', 999, 0, true).viewersText()).assertEqual('999');
      expect(new LiveRoom(3, 'a', 'x', 1000, 0, true).viewersText()).assertEqual('1k');
      expect(new LiveRoom(4, 'a', 'x', 9999, 0, true).viewersText()).assertEqual('9.9k');
      expect(new LiveRoom(5, 'a', 'x', 10000, 0, true).viewersText()).assertEqual('1w');
      expect(new LiveRoom(6, 'a', 'x', 15300, 0, true).viewersText()).assertEqual('1.5w');
      expect(new LiveRoom(7, 'a', 'x', 99999, 0, true).viewersText()).assertEqual('9.9w');
      let tie: LiveCenter = new LiveCenter([
        new LiveRoom(10, 'a', 'x', 100, 0, true),
        new LiveRoom(11, 'b', 'y', 100, 1, true)
      ]);
      let best: LiveRoom | undefined = tie.mostWatched();
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual(10);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0520
     * @tc.name      cross_module_invariant_user_account_points_rounding_and_add_052
     * @tc.desc      Verify UserAccount points conversion floors partial yuan and ignores non positive additions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_user_account_points_rounding_and_add_052', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_user_account_points_rounding_and_add_052');
      let fresh: UserAccount = new UserAccount('nick');
      expect(fresh.points).assertEqual(0);
      expect(fresh.level).assertEqual(1);
      expect(fresh.coupons.length).assertEqual(0);
      expect(fresh.pointsValue().cents()).assertEqual(0);
      let almost: UserAccount = new UserAccount('n', 99);
      expect(almost.pointsValue().cents()).assertEqual(0);
      expect(almost.addPoints(0)).assertEqual(99);
      expect(almost.addPoints(-10)).assertEqual(99);
      expect(almost.addPoints(1)).assertEqual(100);
      expect(almost.pointsValue().cents()).assertEqual(100);
      expect(almost.pointsValue().format()).assertEqual('¥1.00');
      let more: UserAccount = new UserAccount('n', 250);
      expect(more.pointsValue().cents()).assertEqual(200);
      expect(more.pointsValue().format()).assertEqual('¥2.00');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0530
     * @tc.name      cross_module_invariant_user_account_redeem_boundaries_053
     * @tc.desc      Verify UserAccount redeem rejects invalid amounts and consumes exact available points.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_user_account_redeem_boundaries_053', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_user_account_redeem_boundaries_053');
      let account: UserAccount = new UserAccount('n', 100);
      expect(account.redeem(0)).assertFalse();
      expect(account.redeem(-5)).assertFalse();
      expect(account.redeem(101)).assertFalse();
      expect(account.points).assertEqual(100);
      expect(account.redeem(100)).assertTrue();
      expect(account.points).assertEqual(0);
      expect(account.redeem(1)).assertFalse();
      let exact: UserAccount = new UserAccount('n', 50);
      expect(exact.redeem(50)).assertTrue();
      expect(exact.points).assertEqual(0);
      expect(exact.redeem(50)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0540
     * @tc.name      cross_module_invariant_user_account_level_names_and_coupon_counts_054
     * @tc.desc      Verify UserAccount level name thresholds and coupon wallet count.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_user_account_level_names_and_coupon_counts_054', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_user_account_level_names_and_coupon_counts_054');
      let levels: number[] = [0, 1, 2, 3, 4, 5, 10];
      let names: string[] = ['bronze', 'bronze', 'silver', 'gold', 'gold', 'diamond', 'diamond'];
      for (let index: number = 0; index < levels.length; index++) {
        let account: UserAccount = new UserAccount('n', 0, levels[index]);
        expect(account.levelName()).assertEqual(names[index]);
      }
      let withCoupons: UserAccount = new UserAccount('n', 0, 1, COUPONS);
      expect(withCoupons.couponCount()).assertEqual(4);
      expect(new UserAccount('n').couponCount()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0560
     * @tc.name      cross_module_invariant_detail_live_catalog_relationships_056
     * @tc.desc      Verify DetailModel goods and live room goods references reconnect to catalogue entries.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_detail_live_catalog_relationships_056', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_detail_live_catalog_relationships_056');
      let catalog: Catalog = defaultCatalog();
      let detail: DetailModel = detailFor(0);
      expect(detail.goods === catalog.byId(0)).assertTrue();
      expect(detailFor(5).goods.id).assertEqual(5);
      let goodsIds: number[] = [0, 1, 2, 5, 3];
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      for (let index: number = 0; index < LIVE_ROOMS.length; index++) {
        expect(catalog.byId(LIVE_ROOMS[index].goodsId) !== undefined).assertTrue();
      }
      for (let index: number = 0; index < goodsIds.length; index++) {
        let room: LiveRoom | undefined = center.byGoods(goodsIds[index]);
        expect(room !== undefined).assertTrue();
        if (room !== undefined) {
          expect(room.goodsId).assertEqual(goodsIds[index]);
        }
      }
      let live: LiveRoom[] = center.liveRooms();
      for (let index: number = 0; index < live.length; index++) {
        expect(live[index].live).assertTrue();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0570
     * @tc.name      cross_module_invariant_detail_average_stars_extremes_057
     * @tc.desc      Verify DetailModel average stars and positivity rate for extreme and rounded distributions.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_detail_average_stars_extremes_057', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_detail_average_stars_extremes_057');
      let goods: Goods = createGoods(1, 'Solo', 1000);
      let allFive: DetailModel = new DetailModel(goods, [],
        [new Comment('a', 't', 5), new Comment('b', 't', 5), new Comment('c', 't', 5)], []);
      expect(allFive.averageStars()).assertEqual(5);
      expect(allFive.positiveCount()).assertEqual(3);
      expect(allFive.positiveRate()).assertEqual(100);
      let allOne: DetailModel = new DetailModel(goods, [],
        [new Comment('a', 't', 1), new Comment('b', 't', 1), new Comment('c', 't', 1)], []);
      expect(allOne.averageStars()).assertEqual(1);
      expect(allOne.positiveCount()).assertEqual(0);
      expect(allOne.positiveRate()).assertEqual(0);
      let mixed: DetailModel = new DetailModel(goods, [], [
        new Comment('a', 't', 1), new Comment('b', 't', 2), new Comment('c', 't', 3),
        new Comment('d', 't', 4), new Comment('e', 't', 5)
      ], []);
      expect(mixed.averageStars()).assertEqual(3);
      expect(mixed.positiveCount()).assertEqual(2);
      expect(mixed.positiveRate()).assertEqual(40);
      let rounded: DetailModel = new DetailModel(goods, [],
        [new Comment('a', 't', 1), new Comment('b', 't', 2), new Comment('c', 't', 5)], []);
      expect(rounded.averageStars()).assertEqual(2.7);
      expect(rounded.positiveCount()).assertEqual(1);
      expect(rounded.positiveRate()).assertEqual(33);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0580
     * @tc.name      cross_module_invariant_address_full_address_and_copy_isolation_058
     * @tc.desc      Verify Address.fullAddress concatenation and copy independence from the original.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_address_full_address_and_copy_isolation_058', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_address_full_address_and_copy_isolation_058');
      let original: Address = ADDRESSES[0];
      expect(original.fullAddress()).assertEqual('AnhuiAnqingDowntown100 Main Road');
      let copy: Address = original.copy();
      expect(copy !== original).assertTrue();
      expect(copy.id).assertEqual(original.id);
      expect(copy.name).assertEqual('Alice');
      expect(copy.phone).assertEqual('18800001765');
      expect(copy.fullAddress()).assertEqual(original.fullAddress());
      expect(copy.isDefault).assertTrue();
      copy.name = 'Changed';
      copy.isDefault = false;
      expect(original.name).assertEqual('Alice');
      expect(original.isDefault).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0590
     * @tc.name      cross_module_invariant_address_book_add_and_id_assignment_059
     * @tc.desc      Verify AddressBook.add assigns sequential ids and maintains exactly one default address.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_address_book_add_and_id_assignment_059', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_address_book_add_and_id_assignment_059');
      let book: AddressBook = new AddressBook();
      let firstId: number = book.add(createAddress(99, 'A', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road', false));
      expect(firstId).assertEqual(1);
      expect(book.size()).assertEqual(1);
      expect(book.all()[0].id).assertEqual(1);
      expect(book.all()[0].name).assertEqual('A');
      let firstDefault: Address | undefined = book.defaultAddress();
      expect(firstDefault !== undefined).assertTrue();
      if (firstDefault !== undefined) {
        expect(firstDefault.id).assertEqual(1);
      }
      let secondId: number = book.add(createAddress(77, 'B', '13900001234', 'Beijing', 'Beijing',
        'Chaoyang', '200 East Road', false));
      expect(secondId).assertEqual(2);
      expect(book.all()[1].id).assertEqual(2);
      let secondDefault: Address | undefined = book.defaultAddress();
      expect(secondDefault !== undefined).assertTrue();
      if (secondDefault !== undefined) {
        expect(secondDefault.id).assertEqual(1);
      }
      let thirdId: number = book.add(createAddress(55, 'C', '15800005678', 'Guangdong', 'Guangzhou',
        'Tianhe', '300 South Road', true));
      expect(thirdId).assertEqual(3);
      expect(book.indexOf(3)).assertEqual(2);
      expect(book.indexOf(99)).assertEqual(-1);
      let thirdDefault: Address | undefined = book.defaultAddress();
      expect(thirdDefault !== undefined).assertTrue();
      if (thirdDefault !== undefined) {
        expect(thirdDefault.id).assertEqual(3);
      }
      expect(book.all()[0].isDefault).assertFalse();
      expect(book.all()[1].isDefault).assertFalse();
      expect(book.all()[2].isDefault).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0600
     * @tc.name      cross_module_invariant_address_book_update_default_semantics_060
     * @tc.desc      Verify AddressBook.update replaces fields and transfers the default flag correctly.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_address_book_update_default_semantics_060', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_address_book_update_default_semantics_060');
      let book: AddressBook = new AddressBook();
      book.add(createAddress(1, 'A', '18800001765', 'Anhui', 'Anqing', 'Downtown', '100 Main Road'));
      book.add(createAddress(2, 'B', '13900001234', 'Beijing', 'Beijing', 'Chaoyang', '200 East Road'));
      book.add(createAddress(3, 'C', '15800005678', 'Guangdong', 'Guangzhou', 'Tianhe', '300 South Road'));
      expect(book.update(99, createAddress(0, 'X', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road'))).assertFalse();
      expect(book.update(2, createAddress(0, 'B2', '13900001234', 'Beijing',
        'Beijing', 'Chaoyang', '200 East Road'))).assertTrue();
      expect(book.all()[1].name).assertEqual('B2');
      let defaultOne: Address | undefined = book.defaultAddress();
      expect(defaultOne !== undefined).assertTrue();
      if (defaultOne !== undefined) {
        expect(defaultOne.id).assertEqual(1);
      }
      expect(book.update(2, createAddress(0, 'B3', '13900001234', 'Beijing',
        'Beijing', 'Chaoyang', '200 East Road', true))).assertTrue();
      let defaultTwo: Address | undefined = book.defaultAddress();
      expect(defaultTwo !== undefined).assertTrue();
      if (defaultTwo !== undefined) {
        expect(defaultTwo.id).assertEqual(2);
      }
      expect(book.all()[0].isDefault).assertFalse();
      expect(book.update(1, createAddress(0, 'A2', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '100 Main Road', false))).assertTrue();
      let defaultStillTwo: Address | undefined = book.defaultAddress();
      expect(defaultStillTwo !== undefined).assertTrue();
      if (defaultStillTwo !== undefined) {
        expect(defaultStillTwo.id).assertEqual(2);
      }
      expect(book.update(3, createAddress(0, 'C3', '15800005678', 'Guangdong', 'Guangzhou',
        'Tianhe', '300 South Road', true))).assertTrue();
      let defaultThree: Address | undefined = book.defaultAddress();
      expect(defaultThree !== undefined).assertTrue();
      if (defaultThree !== undefined) {
        expect(defaultThree.id).assertEqual(3);
      }
      expect(book.all()[1].isDefault).assertFalse();
      expect(book.all()[2].isDefault).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0610
     * @tc.name      cross_module_invariant_address_book_remove_and_promote_default_061
     * @tc.desc      Verify AddressBook.remove promotes the first survivor when deleting the default entry.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_address_book_remove_and_promote_default_061', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_address_book_remove_and_promote_default_061');
      let book: AddressBook = new AddressBook();
      book.add(createAddress(1, 'A', '18800001765', 'Anhui', 'Anqing', 'Downtown',
        '100 Main Road', false));
      book.add(createAddress(2, 'B', '13900001234', 'Beijing', 'Beijing', 'Chaoyang',
        '200 East Road', false));
      book.add(createAddress(3, 'C', '15800005678', 'Guangdong', 'Guangzhou', 'Tianhe',
        '300 South Road', false));
      expect(book.remove(99)).assertFalse();
      expect(book.remove(2)).assertTrue();
      expect(book.size()).assertEqual(2);
      let defaultAfterNonDefault: Address | undefined = book.defaultAddress();
      expect(defaultAfterNonDefault !== undefined).assertTrue();
      if (defaultAfterNonDefault !== undefined) {
        expect(defaultAfterNonDefault.id).assertEqual(1);
      }
      expect(book.remove(1)).assertTrue();
      expect(book.size()).assertEqual(1);
      let promoted: Address | undefined = book.defaultAddress();
      expect(promoted !== undefined).assertTrue();
      if (promoted !== undefined) {
        expect(promoted.id).assertEqual(3);
      }
      expect(book.all()[0].isDefault).assertTrue();
      expect(book.remove(3)).assertTrue();
      expect(book.size()).assertEqual(0);
      expect(book.defaultAddress() === undefined).assertTrue();
      expect(book.remove(3)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0630
     * @tc.name      cross_module_invariant_address_validation_rule_priority_and_boundaries_063
     * @tc.desc      Verify AddressBook.validate checks fields in priority order and trims whitespace fields.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_address_validation_rule_priority_and_boundaries_063', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_address_validation_rule_priority_and_boundaries_063');
      let book: AddressBook = new AddressBook();
      let base: Address = createAddress(1, 'Alice', '18800001765', 'Anhui', 'Anqing', 'Downtown',
        '100 Main Road');
      expect(book.validate(base)).assertEqual('');
      let noName: Address = createAddress(1, '', '18800001765', 'Anhui', 'Anqing', 'Downtown',
        '100 Main Road');
      expect(book.validate(noName)).assertEqual('NAME_EMPTY');
      let spaces: Address = createAddress(1, '   ', '18800001765', 'Anhui', 'Anqing', 'Downtown',
        '100 Main Road');
      expect(book.validate(spaces)).assertEqual('NAME_EMPTY');
      let both: Address = createAddress(1, '', 'bad', '', '', '', '');
      expect(book.validate(both)).assertEqual('NAME_EMPTY');
      let badPhone: Address = createAddress(1, 'Alice', '123', 'Anhui', 'Anqing', 'Downtown',
        '100 Main Road');
      expect(book.validate(badPhone)).assertEqual('PHONE_INVALID');
      let noProvince: Address = createAddress(1, 'Alice', '18800001765', '', 'Anqing', 'Downtown',
        '100 Main Road');
      expect(book.validate(noProvince)).assertEqual('CITY_EMPTY');
      let noCity: Address = createAddress(1, 'Alice', '18800001765', 'Anhui', '', 'Downtown',
        '100 Main Road');
      expect(book.validate(noCity)).assertEqual('CITY_EMPTY');
      let noDetail: Address = createAddress(1, 'Alice', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '');
      expect(book.validate(noDetail)).assertEqual('DETAIL_EMPTY');
      let spaceDetail: Address = createAddress(1, 'Alice', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '   ');
      expect(book.validate(spaceDetail)).assertEqual('DETAIL_EMPTY');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0650
     * @tc.name      cross_module_invariant_city_index_structure_and_city_counts_065
     * @tc.desc      Verify CityIndex letters, all cities, hot lookup, roots and city letter round trip.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_city_index_structure_and_city_counts_065', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_city_index_structure_and_city_counts_065');
      let index: CityIndex = defaultCityIndex();
      let letters: string[] = index.letters();
      expect(letters.join(',')).assertEqual('A,B,C,F,G,H,J,L,N,Q,S,T,X,Y,Z');
      expect(letters.length).assertEqual(15);
      expect(index.allCities().length).assertEqual(30);
      expect(index.cityCount()).assertEqual(30);
      let hot: string[] = index.hotCities();
      expect(hot.length).assertEqual(12);
      expect(hot[0]).assertEqual('Beijing');
      expect(index.isHot('Beijing')).assertTrue();
      expect(index.isHot('Shenzhen')).assertTrue();
      expect(index.isHot('Anqing')).assertFalse();
      expect(index.isHot('')).assertFalse();
      let a: CityNode | undefined = index.rootOf('A');
      expect(a !== undefined).assertTrue();
      if (a !== undefined) {
        let names: string[] = a.childNames();
        expect(names.length).assertEqual(2);
        expect(names[0]).assertEqual('Anhui');
        expect(names[1]).assertEqual('Anqing');
        expect(a.isLeaf()).assertFalse();
      }
      expect(index.rootOf('E') === undefined).assertTrue();
      expect(index.citiesOf('E').length).assertEqual(0);
      expect(index.citiesOf('L').join(',')).assertEqual('Liaoning');
      let l: CityNode | undefined = index.rootOf('L');
      expect(l !== undefined).assertTrue();
      if (l !== undefined) {
        expect(l.isLeaf()).assertFalse();
      }
      for (let i: number = 0; i < letters.length; i++) {
        let cities: string[] = index.citiesOf(letters[i]);
        for (let j: number = 0; j < cities.length; j++) {
          expect(index.findLetterOf(cities[j])).assertEqual(letters[i]);
        }
      }
      expect(index.findLetterOf('Shenzhen')).assertEqual('');
      expect(index.findLetterOf('Unknown')).assertEqual('');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0660
     * @tc.name      cross_module_invariant_city_index_custom_childless_root_and_copy_isolation_066
     * @tc.desc      Verify childless roots still expose letters and hotCities returns a defensive copy.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_city_index_custom_childless_root_and_copy_isolation_066', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_city_index_custom_childless_root_and_copy_isolation_066');
      let roots: CityNode[] = [new CityNode('A'), new CityNode('B', [new CityNode('Baoji')])];
      let index: CityIndex = new CityIndex(roots, ['X']);
      expect(index.letters().join(',')).assertEqual('A,B');
      let a: CityNode | undefined = index.rootOf('A');
      expect(a !== undefined).assertTrue();
      if (a !== undefined) {
        expect(a.isLeaf()).assertTrue();
        expect(a.childNames().length).assertEqual(0);
      }
      expect(index.citiesOf('A').length).assertEqual(0);
      expect(index.allCities().join(',')).assertEqual('Baoji');
      expect(index.cityCount()).assertEqual(1);
      expect(index.findLetterOf('Baoji')).assertEqual('B');
      expect(index.findLetterOf('x')).assertEqual('');
      expect(index.isHot('X')).assertTrue();
      expect(index.isHot('x')).assertFalse();
      let hot: string[] = index.hotCities();
      hot.push('Y');
      expect(hot.length).assertEqual(2);
      expect(index.hotCities().length).assertEqual(1);
      expect(index.isHot('Y')).assertFalse();
      let b: CityNode | undefined = index.rootOf('B');
      expect(b !== undefined).assertTrue();
      if (b !== undefined) {
        expect(b.isLeaf()).assertFalse();
        expect(b.childNames().join(',')).assertEqual('Baoji');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0670
     * @tc.name      cross_module_invariant_breakpoint_resolution_boundaries_067
     * @tc.desc      Verify BreakpointUtil resolves sm, md and lg boundaries and validates known names.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_breakpoint_resolution_boundaries_067', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_breakpoint_resolution_boundaries_067');
      expect(BreakpointUtil.resolve(-10)).assertEqual('sm');
      expect(BreakpointUtil.resolve(0)).assertEqual('sm');
      expect(BreakpointUtil.resolve(519)).assertEqual('sm');
      expect(BreakpointUtil.resolve(520)).assertEqual('md');
      expect(BreakpointUtil.resolve(700)).assertEqual('md');
      expect(BreakpointUtil.resolve(839)).assertEqual('md');
      expect(BreakpointUtil.resolve(840)).assertEqual('lg');
      expect(BreakpointUtil.resolve(2000)).assertEqual('lg');
      expect(BreakpointUtil.columns('sm')).assertEqual(1);
      expect(BreakpointUtil.columns('md')).assertEqual(2);
      expect(BreakpointUtil.columns('lg')).assertEqual(3);
      expect(BreakpointUtil.columns('unknown')).assertEqual(3);
      expect(BreakpointUtil.swiperDisplay('sm')).assertEqual(1);
      expect(BreakpointUtil.swiperDisplay('md')).assertEqual(2);
      expect(BreakpointUtil.swiperDisplay('lg')).assertEqual(3);
      expect(BreakpointUtil.isKnown('sm')).assertTrue();
      expect(BreakpointUtil.isKnown('md')).assertTrue();
      expect(BreakpointUtil.isKnown('lg')).assertTrue();
      expect(BreakpointUtil.isKnown('xl')).assertFalse();
      expect(BreakpointUtil.isKnown('')).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0690
     * @tc.name      cross_module_invariant_shop_url_parsing_edge_cases_069
     * @tc.desc      Verify ShopUrl.parse handles missing, malformed, negative and unknown query parameters.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_shop_url_parsing_edge_cases_069', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_shop_url_parsing_edge_cases_069');
      let empty: ShopUrl = ShopUrl.parse('');
      expect(empty.page).assertEqual('');
      expect(empty.goodsId).assertEqual(-1);
      expect(empty.valid).assertFalse();
      let detail: ShopUrl = ShopUrl.parse('DetailPage');
      expect(detail.page).assertEqual('DetailPage');
      expect(detail.goodsId).assertEqual(-1);
      expect(detail.valid).assertTrue();
      let withId: ShopUrl = ShopUrl.parse('DetailPage?id=5');
      expect(withId.page).assertEqual('DetailPage');
      expect(withId.goodsId).assertEqual(5);
      expect(withId.valid).assertTrue();
      let shopping: ShopUrl = ShopUrl.parse('ShopCartPage?foo=1&id=7&bar=2');
      expect(shopping.page).assertEqual('ShopCartPage');
      expect(shopping.goodsId).assertEqual(7);
      expect(shopping.valid).assertTrue();
      let invalidId: ShopUrl = ShopUrl.parse('DetailPage?id=abc');
      expect(invalidId.goodsId).assertEqual(-1);
      expect(invalidId.valid).assertTrue();
      let missingId: ShopUrl = ShopUrl.parse('DetailPage?id=');
      expect(missingId.goodsId).assertEqual(-1);
      let negative: ShopUrl = ShopUrl.parse('DetailPage?id=-1');
      expect(negative.goodsId).assertEqual(-1);
      expect(negative.valid).assertTrue();
      let unknown: ShopUrl = ShopUrl.parse('UnknownPage?id=3');
      expect(unknown.page).assertEqual('UnknownPage');
      expect(unknown.goodsId).assertEqual(3);
      expect(unknown.valid).assertFalse();
      expect(new ShopUrl('DetailPage').withGoods(7)).assertEqual('DetailPage?id=7');
      expect(new ShopUrl('BadPage').withGoods(3)).assertEqual('BadPage?id=3');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0710
     * @tc.name      cross_module_invariant_task_queue_enqueue_drain_and_pending_071
     * @tc.desc      Verify TaskQueue pending counts and drain ordering across multiple batches.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_task_queue_enqueue_drain_and_pending_071', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_task_queue_enqueue_drain_and_pending_071');
      let queue: TaskQueue = new TaskQueue();
      expect(queue.pending()).assertEqual(0);
      let firstResults: number[] = await queue.drain();
      expect(firstResults.length).assertEqual(0);
      expect(queue.enqueue(async (): Promise<number> => {
        return 11;
      })).assertEqual(1);
      expect(queue.enqueue(async (): Promise<number> => {
        return 22;
      })).assertEqual(2);
      expect(queue.enqueue(async (): Promise<number> => {
        return 33;
      })).assertEqual(3);
      expect(queue.pending()).assertEqual(3);
      let results: number[] = await queue.drain();
      expect(results.length).assertEqual(3);
      expect(results[0]).assertEqual(11);
      expect(results[1]).assertEqual(22);
      expect(results[2]).assertEqual(33);
      expect(queue.pending()).assertEqual(0);
      let again: number[] = await queue.drain();
      expect(again.length).assertEqual(0);
      expect(queue.enqueue(async (): Promise<number> => {
        return 44;
      })).assertEqual(1);
      expect(queue.pending()).assertEqual(1);
      let last: number[] = await queue.drain();
      expect(last.length).assertEqual(1);
      expect(last[0]).assertEqual(44);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0730
     * @tc.name      cross_module_invariant_end_to_end_purchase_pipeline_073
     * @tc.desc      Verify catalogue, cart, coupon, order, account, address and live data stay consistent in one purchase flow.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_end_to_end_purchase_pipeline_073', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_end_to_end_purchase_pipeline_073');
      let cart: Cart = cartWith([cartLine(0, 499900, 1, true), cartLine(4, 8900, 2, true)]);
      let catalog: Catalog = defaultCatalog();
      let phone: Goods | undefined = catalog.byId(0);
      let tea: Goods | undefined = catalog.byId(4);
      expect(phone !== undefined).assertTrue();
      expect(tea !== undefined).assertTrue();
      expect(cart.subtotal().cents()).assertEqual(517700);
      let book: CouponBook = defaultCouponBook();
      expect(cart.totalWithCoupon(book).cents()).assertEqual(5000);
      expect(cart.payable(book).cents()).assertEqual(512700);
      let order: Order = new Order(9001, cart.selectedLines(), OrderState.OBLIGATION, 1200);
      expect(order.total().cents()).assertEqual(517700);
      expect(order.advance()).assertTrue();
      expect(order.advance()).assertTrue();
      expect(order.advance()).assertTrue();
      expect(order.advance()).assertTrue();
      expect(order.state).assertEqual(OrderState.COMPLETED);
      expect(order.isFinal()).assertTrue();
      let center: OrderCenter = new OrderCenter([order]);
      expect(center.spent().cents()).assertEqual(517700);
      expect(center.counts().completed).assertEqual(1);
      expect(center.counts().total).assertEqual(1);
      let latest: Order | undefined = center.latest();
      expect(latest !== undefined).assertTrue();
      if (latest !== undefined) {
        expect(latest.id).assertEqual(9001);
      }
      let bookAddress: AddressBook = new AddressBook();
      let addressId: number = bookAddress.add(ADDRESSES[0].copy());
      expect(addressId).assertEqual(1);
      expect(bookAddress.defaultAddress() !== undefined).assertTrue();
      expect(bookAddress.validate(ADDRESSES[0].copy())).assertEqual('');
      let account: UserAccount = new UserAccount('buyer', 250, 3, COUPONS);
      expect(account.pointsValue().cents()).assertEqual(200);
      expect(account.levelName()).assertEqual('gold');
      expect(account.couponCount()).assertEqual(4);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0740
     * @tc.name      cross_module_invariant_end_to_end_failure_and_recovery_paths_074
     * @tc.desc      Verify out of stock add, unusable coupons, cancelled orders and invalid addresses fail safely.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('cross_module_invariant_end_to_end_failure_and_recovery_paths_074', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_end_to_end_failure_and_recovery_paths_074');
      let cart: Cart = new Cart();
      expect(cart.add(6, 19900, 1, 0)).assertEqual(0);
      expect(cart.isEmpty()).assertTrue();
      cart.add(1, 1000, 2, 10);
      expect(cart.quantityOf(1)).assertEqual(2);
      let subtotal: Money = new Money(5000);
      let highBook: CouponBook = new CouponBook([new Coupon('HIGH', 'high', 1000000, 5000)]);
      expect(highBook.best(subtotal) === undefined).assertTrue();
      expect(highBook.bestDiscount(subtotal).cents()).assertEqual(0);
      expect(highBook.payable(subtotal).cents()).assertEqual(5000);
      let order: Order = new Order(2, orderLines(0, 1000, 1), OrderState.OBLIGATION, 5);
      expect(order.cancel()).assertTrue();
      expect(order.state).assertEqual(OrderState.CANCELLED);
      expect(order.refund()).assertFalse();
      expect(order.advance()).assertFalse();
      let center: OrderCenter = new OrderCenter([order]);
      expect(center.spent().cents()).assertEqual(0);
      let book: AddressBook = new AddressBook();
      let invalid: Address = createAddress(1, 'Alice', '18800001765', 'Anhui', 'Anqing',
        'Downtown', '   ');
      expect(book.validate(invalid)).assertEqual('DETAIL_EMPTY');
      let account: UserAccount = new UserAccount('n', 10);
      expect(account.redeem(11)).assertFalse();
      expect(account.points).assertEqual(10);
      expect(cart.payable(emptyCouponBook()).cents()).assertEqual(2000);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CROSS_MODULE_INVARIANT_0750
     * @tc.name      cross_module_invariant_cross_module_catalog_detail_live_coupon_consistency_075
     * @tc.desc      Verify catalogue, detail, live room, coupon wallet, city index and address fixtures agree.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('cross_module_invariant_cross_module_catalog_detail_live_coupon_consistency_075', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: cross_module_invariant_cross_module_catalog_detail_live_coupon_consistency_075');
      let catalog: Catalog = defaultCatalog();
      expect(catalog.count()).assertEqual(16);
      expect(catalog.categories().length).assertEqual(5);
      let detail: DetailModel = detailFor(0);
      expect(detail.goods === catalog.byId(0)).assertTrue();
      expect(detail.commentCount()).assertEqual(10);
      let live: LiveCenter = new LiveCenter(LIVE_ROOMS);
      expect(live.all().length).assertEqual(5);
      expect(live.liveRooms().length).assertEqual(4);
      for (let index: number = 0; index < LIVE_ROOMS.length; index++) {
        expect(catalog.byId(LIVE_ROOMS[index].goodsId) !== undefined).assertTrue();
      }
      expect(live.totalViewers()).assertEqual(26895);
      let account: UserAccount = new UserAccount('buyer', 200, 2, COUPONS);
      expect(account.couponCount()).assertEqual(defaultCouponBook().size());
      expect(account.pointsValue().cents()).assertEqual(200);
      expect(account.levelName()).assertEqual('silver');
      let index: CityIndex = defaultCityIndex();
      expect(index.cityCount()).assertEqual(30);
      expect(index.hotCities().length).assertEqual(12);
      let book: AddressBook = new AddressBook();
      let added: number = book.add(ADDRESSES[1].copy());
      expect(added).assertEqual(1);
      let defaultAddress: Address | undefined = book.defaultAddress();
      expect(defaultAddress !== undefined).assertTrue();
      if (defaultAddress !== undefined) {
        expect(defaultAddress.phone).assertEqual('13900001234');
        expect(defaultAddress.fullAddress()).assertEqual('BeijingBeijingChaoyang200 East Road');
      }
    });
  });
}
