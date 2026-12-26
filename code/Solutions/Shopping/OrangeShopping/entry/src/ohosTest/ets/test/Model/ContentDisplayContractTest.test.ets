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
import { Comment, DetailModel, LiveCenter, LiveRoom, Money, Valuation } from '../Shared/ShopModel';
import {
  COMMENTS,
  DETAIL_CHOICES,
  DETAIL_IMAGES,
  LIVE_ROOMS,
  PRODUCTS,
  detailFor
} from '../Shared/TestData';
import { throwsSync } from '../Shared/AsyncSupport';
import { yieldToEventLoop } from '../Shared/TestDriver';

const DOMAIN: number = 0x0000;
const TAG: string = 'OrangeShoppingTest';

export default function contentDisplayContractTest() {
  describe('OrangeShoppingContentDisplayContract', () => {
    beforeAll(() => {
      hilog.info(DOMAIN, TAG, '%{public}s', 'content display contract suite prepared');
    });

    afterEach(async () => {
      await yieldToEventLoop();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0010
     * @tc.name      content_display_comment_default_stars_is_five_001
     * @tc.desc      Verify a comment without an explicit rating defaults to five stars and positive.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_comment_default_stars_is_five_001', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_default_stars_is_five_001');
      let comment: Comment = new Comment('alice', 'solid product');
      expect(comment.stars).assertEqual(5);
      expect(comment.user).assertEqual('alice');
      expect(comment.text).assertEqual('solid product');
      expect(comment.isPositive()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0020
     * @tc.name      content_display_comment_positive_threshold_starts_at_four_002
     * @tc.desc      Verify four stars counts as positive while three stars does not.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_comment_positive_threshold_starts_at_four_002', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_positive_threshold_starts_at_four_002');
      let four: Comment = new Comment('u1', 'good', 4);
      let three: Comment = new Comment('u2', 'average', 3);
      expect(four.isPositive()).assertTrue();
      expect(three.isPositive()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0030
     * @tc.name      content_display_comment_positive_for_all_high_stars_003
     * @tc.desc      Verify every rating from four to five stars is classified as positive.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_comment_positive_for_all_high_stars_003', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_positive_for_all_high_stars_003');
      let ratings: number[] = [4, 5];
      for (let index: number = 0; index < ratings.length; index++) {
        let comment: Comment = new Comment('u', 'text', ratings[index]);
        expect(comment.isPositive()).assertTrue();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0040
     * @tc.name      content_display_comment_negative_for_low_stars_004
     * @tc.desc      Verify ratings one through three are never classified as positive.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_comment_negative_for_low_stars_004', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_negative_for_low_stars_004');
      let ratings: number[] = [1, 2, 3];
      for (let index: number = 0; index < ratings.length; index++) {
        let comment: Comment = new Comment('u', 'text', ratings[index]);
        expect(comment.isPositive()).assertFalse();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0050
     * @tc.name      content_display_comment_masked_user_short_names_stay_unchanged_005
     * @tc.desc      Verify user names of seven characters or fewer are returned verbatim.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_comment_masked_user_short_names_stay_unchanged_005', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_masked_user_short_names_stay_unchanged_005');
      expect(new Comment('a', 'text', 5).maskedUser()).assertEqual('a');
      expect(new Comment('1234567', 'text', 5).maskedUser()).assertEqual('1234567');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0060
     * @tc.name      content_display_comment_masked_user_eight_char_name_006
     * @tc.desc      Verify an eight character name keeps three leading and four trailing characters.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_comment_masked_user_eight_char_name_006', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_masked_user_eight_char_name_006');
      let comment: Comment = new Comment('12345678', 'text', 5);
      expect(comment.maskedUser()).assertEqual('123****5678');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0070
     * @tc.name      content_display_comment_masked_user_phone_numbers_007
     * @tc.desc      Verify eleven digit phone numbers are masked in the middle four digits.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_comment_masked_user_phone_numbers_007', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_masked_user_phone_numbers_007');
      let comment: Comment = new Comment('18800001765', 'text', 5);
      expect(comment.maskedUser()).assertEqual('188****1765');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0080
     * @tc.name      content_display_comment_masked_user_long_name_keeps_head_and_tail_008
     * @tc.desc      Verify long names preserve exactly three leading and four trailing characters.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_comment_masked_user_long_name_keeps_head_and_tail_008', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_masked_user_long_name_keeps_head_and_tail_008');
      let comment: Comment = new Comment('abcdefghijklmno', 'text', 4);
      expect(comment.maskedUser()).assertEqual('abc****lmno');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0090
     * @tc.name      content_display_comment_masking_preserves_text_and_stars_009
     * @tc.desc      Verify masking the user does not alter the comment text or star rating.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_comment_masking_preserves_text_and_stars_009', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_masking_preserves_text_and_stars_009');
      let comment: Comment = new Comment('18800001765', 'matches the description', 5);
      let masked: string = comment.maskedUser();
      expect(masked).assertEqual('188****1765');
      expect(comment.text).assertEqual('matches the description');
      expect(comment.stars).assertEqual(5);
      expect(comment.isPositive()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0100
     * @tc.name      content_display_detail_default_selection_is_first_choice_010
     * @tc.desc      Verify a detail model with choices starts on the first choice.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_default_selection_is_first_choice_010', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_default_selection_is_first_choice_010');
      let detail: DetailModel = detailFor(0);
      expect(detail.selectedChoice).assertEqual(0);
      expect(detail.choiceName()).assertEqual('black');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0110
     * @tc.name      content_display_detail_image_and_comment_counts_match_fixtures_011
     * @tc.desc      Verify image and comment counts equal the shared fixture sizes.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_image_and_comment_counts_match_fixtures_011', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_image_and_comment_counts_match_fixtures_011');
      let detail: DetailModel = detailFor(0);
      expect(detail.imageCount()).assertEqual(DETAIL_IMAGES.length);
      expect(detail.imageCount()).assertEqual(4);
      expect(detail.commentCount()).assertEqual(COMMENTS.length);
      expect(detail.commentCount()).assertEqual(10);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0120
     * @tc.name      content_display_detail_positive_count_matches_comment_fixture_012
     * @tc.desc      Verify the positive comment count matches the fixture ratings.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_positive_count_matches_comment_fixture_012', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_positive_count_matches_comment_fixture_012');
      let detail: DetailModel = detailFor(0);
      let expected: number = 0;
      for (let index: number = 0; index < COMMENTS.length; index++) {
        if (COMMENTS[index].stars >= 4) {
          expected++;
        }
      }
      expect(expected).assertEqual(6);
      expect(detail.positiveCount()).assertEqual(expected);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0130
     * @tc.name      content_display_detail_positive_rate_matches_comment_fixture_013
     * @tc.desc      Verify positive rate is the rounded percentage of positive comments.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_positive_rate_matches_comment_fixture_013', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_positive_rate_matches_comment_fixture_013');
      let detail: DetailModel = detailFor(0);
      expect(detail.positiveCount()).assertEqual(6);
      expect(detail.positiveRate()).assertEqual(60);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0140
     * @tc.name      content_display_detail_average_stars_matches_comment_fixture_014
     * @tc.desc      Verify average stars equals the rounded one decimal mean of fixture ratings.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_average_stars_matches_comment_fixture_014', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_average_stars_matches_comment_fixture_014');
      let detail: DetailModel = detailFor(0);
      expect(detail.averageStars()).assertEqual(3.7);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0150
     * @tc.name      content_display_detail_empty_comments_have_zero_metrics_015
     * @tc.desc      Verify zero comments produce zero count, rate and average without dividing by zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_empty_comments_have_zero_metrics_015', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_empty_comments_have_zero_metrics_015');
      let detail: DetailModel = new DetailModel(PRODUCTS[0], [], [], []);
      expect(detail.imageCount()).assertEqual(0);
      expect(detail.commentCount()).assertEqual(0);
      expect(detail.positiveCount()).assertEqual(0);
      expect(detail.positiveRate()).assertEqual(0);
      expect(detail.averageStars()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0160
     * @tc.name      content_display_detail_all_positive_comments_yield_full_rate_and_five_stars_016
     * @tc.desc      Verify unanimous five star feedback produces a hundred percent rate and five average.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_all_positive_comments_yield_full_rate_and_five_stars_016', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_all_positive_comments_yield_full_rate_and_five_stars_016');
      let comments: Comment[] = [
        new Comment('u1', 'great', 5),
        new Comment('u2', 'great', 5),
        new Comment('u3', 'great', 5)
      ];
      let detail: DetailModel = new DetailModel(PRODUCTS[0], [], comments, []);
      expect(detail.positiveCount()).assertEqual(3);
      expect(detail.positiveRate()).assertEqual(100);
      expect(detail.averageStars()).assertEqual(5);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0170
     * @tc.name      content_display_detail_all_negative_comments_yield_zero_rate_017
     * @tc.desc      Verify unanimous low ratings produce a zero percent positive rate.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_all_negative_comments_yield_zero_rate_017', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_all_negative_comments_yield_zero_rate_017');
      let comments: Comment[] = [
        new Comment('u1', 'poor', 1),
        new Comment('u2', 'poor', 2),
        new Comment('u3', 'poor', 3)
      ];
      let detail: DetailModel = new DetailModel(PRODUCTS[0], [], comments, []);
      expect(detail.positiveCount()).assertEqual(0);
      expect(detail.positiveRate()).assertEqual(0);
      expect(detail.averageStars()).assertEqual(2);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0180
     * @tc.name      content_display_detail_average_stars_rounds_to_one_decimal_018
     * @tc.desc      Verify average star ratings are rounded to a single decimal place.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_detail_average_stars_rounds_to_one_decimal_018', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_average_stars_rounds_to_one_decimal_018');
      let comments: Comment[] = [
        new Comment('u1', 'good', 5),
        new Comment('u2', 'good', 4),
        new Comment('u3', 'good', 4)
      ];
      let detail: DetailModel = new DetailModel(PRODUCTS[0], [], comments, []);
      expect(detail.averageStars()).assertEqual(4.3);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0190
     * @tc.name      content_display_detail_select_valid_choice_updates_name_019
     * @tc.desc      Verify selecting a valid choice index changes the active choice name.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_select_valid_choice_updates_name_019', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_select_valid_choice_updates_name_019');
      let detail: DetailModel = detailFor(0);
      expect(detail.selectChoice(2)).assertTrue();
      expect(detail.selectedChoice).assertEqual(2);
      expect(detail.choiceName()).assertEqual('blue');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0200
     * @tc.name      content_display_detail_select_negative_choice_fails_and_keeps_selection_020
     * @tc.desc      Verify a negative choice index is rejected without changing the active choice.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_select_negative_choice_fails_and_keeps_selection_020', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_select_negative_choice_fails_and_keeps_selection_020');
      let detail: DetailModel = detailFor(0);
      expect(detail.selectChoice(-1)).assertFalse();
      expect(detail.selectedChoice).assertEqual(0);
      expect(detail.choiceName()).assertEqual('black');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0210
     * @tc.name      content_display_detail_select_beyond_last_choice_fails_and_keeps_selection_021
     * @tc.desc      Verify an index past the last choice is rejected without changing the active choice.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_select_beyond_last_choice_fails_and_keeps_selection_021', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_select_beyond_last_choice_fails_and_keeps_selection_021');
      let detail: DetailModel = detailFor(0);
      expect(detail.selectChoice(3)).assertFalse();
      expect(detail.selectedChoice).assertEqual(0);
      expect(detail.choiceName()).assertEqual('black');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0220
     * @tc.name      content_display_detail_empty_choices_have_minus_one_selection_and_empty_name_022
     * @tc.desc      Verify a detail model without choices starts at minus one and has no choice name.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_detail_empty_choices_have_minus_one_selection_and_empty_name_022', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_empty_choices_have_minus_one_selection_and_empty_name_022');
      let detail: DetailModel = new DetailModel(PRODUCTS[0], DETAIL_IMAGES, COMMENTS, []);
      expect(detail.selectedChoice).assertEqual(-1);
      expect(detail.choiceName()).assertEqual('');
      expect(detail.selectChoice(0)).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0230
     * @tc.name      content_display_detail_select_each_choice_in_sequence_023
     * @tc.desc      Verify every choice can be selected in turn and reflected by choiceName.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_detail_select_each_choice_in_sequence_023', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_select_each_choice_in_sequence_023');
      let detail: DetailModel = detailFor(0);
      for (let index: number = 0; index < DETAIL_CHOICES.length; index++) {
        expect(detail.selectChoice(index)).assertTrue();
        expect(detail.selectedChoice).assertEqual(index);
        expect(detail.choiceName()).assertEqual(DETAIL_CHOICES[index]);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0240
     * @tc.name      content_display_detail_metrics_are_independent_of_chosen_choice_024
     * @tc.desc      Verify changing the selected choice does not affect comment metrics.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_detail_metrics_are_independent_of_chosen_choice_024', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_metrics_are_independent_of_chosen_choice_024');
      let detail: DetailModel = detailFor(0);
      let rate: number = detail.positiveRate();
      let stars: number = detail.averageStars();
      detail.selectChoice(1);
      detail.selectChoice(2);
      expect(detail.positiveRate()).assertEqual(rate);
      expect(detail.averageStars()).assertEqual(stars);
      expect(detail.choiceName()).assertEqual('blue');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0250
     * @tc.name      content_display_valuation_zero_discount_keeps_original_price_025
     * @tc.desc      Verify zero percent discount leaves the original price untouched and unsaved.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_valuation_zero_discount_keeps_original_price_025', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_zero_discount_keeps_original_price_025');
      let valuation: Valuation = new Valuation(new Money(10000), 0);
      expect(valuation.finalPrice().cents()).assertEqual(10000);
      expect(valuation.saved().cents()).assertEqual(0);
      expect(valuation.isDiscounted()).assertFalse();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0260
     * @tc.name      content_display_valuation_half_discount_halves_price_026
     * @tc.desc      Verify a fifty percent discount halves the price and saves the other half.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_valuation_half_discount_halves_price_026', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_half_discount_halves_price_026');
      let valuation: Valuation = new Valuation(new Money(10000), 50);
      expect(valuation.finalPrice().cents()).assertEqual(5000);
      expect(valuation.saved().cents()).assertEqual(5000);
      expect(valuation.isDiscounted()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0270
     * @tc.name      content_display_valuation_full_discount_yields_zero_price_027
     * @tc.desc      Verify a full hundred percent discount reduces the payable price to zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_valuation_full_discount_yields_zero_price_027', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_full_discount_yields_zero_price_027');
      let valuation: Valuation = new Valuation(new Money(10000), 100);
      expect(valuation.finalPrice().cents()).assertEqual(0);
      expect(valuation.saved().cents()).assertEqual(10000);
      expect(valuation.finalPrice().isZero()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0280
     * @tc.name      content_display_valuation_over_hundred_discount_clamps_to_zero_028
     * @tc.desc      Verify a discount above one hundred percent is clamped to a zero payable price.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_valuation_over_hundred_discount_clamps_to_zero_028', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_over_hundred_discount_clamps_to_zero_028');
      let valuation: Valuation = new Valuation(new Money(10000), 140);
      expect(valuation.finalPrice().cents()).assertEqual(0);
      expect(valuation.saved().cents()).assertEqual(10000);
      expect(valuation.isDiscounted()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0290
     * @tc.name      content_display_valuation_small_discount_rounds_to_nearest_cent_029
     * @tc.desc      Verify percentage arithmetic rounds payable cents to the nearest integer.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_valuation_small_discount_rounds_to_nearest_cent_029', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_small_discount_rounds_to_nearest_cent_029');
      let valuation: Valuation = new Valuation(new Money(1001), 10);
      expect(valuation.finalPrice().cents()).assertEqual(901);
      expect(valuation.saved().cents()).assertEqual(100);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0300
     * @tc.name      content_display_valuation_is_discounted_only_for_positive_percent_030
     * @tc.desc      Verify isDiscounted tracks strictly positive discount percentages.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_valuation_is_discounted_only_for_positive_percent_030', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_is_discounted_only_for_positive_percent_030');
      expect(new Valuation(new Money(1000), 0).isDiscounted()).assertFalse();
      expect(new Valuation(new Money(1000), 1).isDiscounted()).assertTrue();
      expect(new Valuation(new Money(1000), 100).isDiscounted()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0310
     * @tc.name      content_display_valuation_negative_discount_is_rejected_031
     * @tc.desc      Verify a negative discount percentage is rejected by the underlying percentage check.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_valuation_negative_discount_is_rejected_031', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_negative_discount_is_rejected_031');
      let valuation: Valuation = new Valuation(new Money(1000), -10);
      let thrown: boolean = throwsSync(() => {
        valuation.finalPrice();
      });
      expect(thrown).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0320
     * @tc.name      content_display_valuation_saved_plus_final_equals_original_032
     * @tc.desc      Verify final price and saved amount always reconstruct the original price.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_valuation_saved_plus_final_equals_original_032', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_saved_plus_final_equals_original_032');
      let discounts: number[] = [0, 10, 25, 50, 75, 90, 100, 130];
      let original: number = 12345;
      for (let index: number = 0; index < discounts.length; index++) {
        let valuation: Valuation = new Valuation(new Money(original), discounts[index]);
        expect(valuation.finalPrice().cents() + valuation.saved().cents()).assertEqual(original);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0330
     * @tc.name      content_display_live_room_viewers_below_thousand_are_plain_digits_033
     * @tc.desc      Verify viewer counts below one thousand render as plain digit strings.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_room_viewers_below_thousand_are_plain_digits_033', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_below_thousand_are_plain_digits_033');
      expect(new LiveRoom(0, 'a', 'anchor', 0, 0).viewersText()).assertEqual('0');
      expect(new LiveRoom(1, 'a', 'anchor', 75, 0).viewersText()).assertEqual('75');
      expect(new LiveRoom(2, 'a', 'anchor', 520, 0).viewersText()).assertEqual('520');
      expect(new LiveRoom(3, 'a', 'anchor', 999, 0).viewersText()).assertEqual('999');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0340
     * @tc.name      content_display_live_room_viewers_at_thousand_shows_one_k_034
     * @tc.desc      Verify exactly one thousand viewers renders as one k.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_room_viewers_at_thousand_shows_one_k_034', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_at_thousand_shows_one_k_034');
      let room: LiveRoom = new LiveRoom(0, 'a', 'anchor', 1000, 0);
      expect(room.viewersText()).assertEqual('1k');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0350
     * @tc.name      content_display_live_room_viewers_1200_shows_1_2k_035
     * @tc.desc      Verify twelve hundred viewers renders as 1.2k.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_room_viewers_1200_shows_1_2k_035', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_1200_shows_1_2k_035');
      let room: LiveRoom = new LiveRoom(1, 'a', 'anchor', 1200, 1);
      expect(room.viewersText()).assertEqual('1.2k');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0360
     * @tc.name      content_display_live_room_viewers_9999_shows_9_9k_036
     * @tc.desc      Verify the largest four digit viewer count renders as 9.9k.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_live_room_viewers_9999_shows_9_9k_036', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_9999_shows_9_9k_036');
      let room: LiveRoom = new LiveRoom(2, 'a', 'anchor', 9999, 2);
      expect(room.viewersText()).assertEqual('9.9k');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0370
     * @tc.name      content_display_live_room_viewers_at_ten_thousand_shows_one_w_037
     * @tc.desc      Verify exactly ten thousand viewers switches to the w unit.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_room_viewers_at_ten_thousand_shows_one_w_037', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_at_ten_thousand_shows_one_w_037');
      let room: LiveRoom = new LiveRoom(3, 'a', 'anchor', 10000, 3);
      expect(room.viewersText()).assertEqual('1w');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0380
     * @tc.name      content_display_live_room_viewers_15300_shows_1_5w_038
     * @tc.desc      Verify fifteen thousand three hundred viewers renders as 1.5w.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_room_viewers_15300_shows_1_5w_038', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_15300_shows_1_5w_038');
      let room: LiveRoom = new LiveRoom(4, 'a', 'anchor', 15300, 4);
      expect(room.viewersText()).assertEqual('1.5w');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0390
     * @tc.name      content_display_live_room_viewers_round_down_fractional_part_039
     * @tc.desc      Verify formatted viewer counts truncate rather than round up.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_live_room_viewers_round_down_fractional_part_039', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_viewers_round_down_fractional_part_039');
      let small: LiveRoom = new LiveRoom(0, 'a', 'anchor', 1999, 0);
      let large: LiveRoom = new LiveRoom(1, 'a', 'anchor', 10999, 1);
      expect(small.viewersText()).assertEqual('1.9k');
      expect(large.viewersText()).assertEqual('1w');
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0400
     * @tc.name      content_display_live_room_default_is_live_040
     * @tc.desc      Verify a live room constructed without a status flag defaults to live.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_room_default_is_live_040', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_room_default_is_live_040');
      let room: LiveRoom = new LiveRoom(9, 'title', 'anchor', 300, 7);
      expect(room.live).assertTrue();
      expect(room.id).assertEqual(9);
      expect(room.goodsId).assertEqual(7);
      expect(room.viewers).assertEqual(300);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0410
     * @tc.name      content_display_live_center_copies_input_room_array_041
     * @tc.desc      Verify LiveCenter copies the input array so external mutation does not leak in.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_live_center_copies_input_room_array_041', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_copies_input_room_array_041');
      let rooms: LiveRoom[] = [new LiveRoom(0, 'a', 'anchor', 100, 0)];
      let center: LiveCenter = new LiveCenter(rooms);
      rooms.push(new LiveRoom(1, 'b', 'anchor', 200, 1));
      expect(center.all().length).assertEqual(1);
      expect(center.totalViewers()).assertEqual(100);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0420
     * @tc.name      content_display_live_center_live_rooms_exclude_ended_rooms_042
     * @tc.desc      Verify liveRooms returns only rooms still marked live, in original order.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_live_rooms_exclude_ended_rooms_042', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_live_rooms_exclude_ended_rooms_042');
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let active: LiveRoom[] = center.liveRooms();
      expect(active.length).assertEqual(4);
      expect(active[0].id).assertEqual(0);
      expect(active[1].id).assertEqual(1);
      expect(active[2].id).assertEqual(2);
      expect(active[3].id).assertEqual(4);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0430
     * @tc.name      content_display_live_center_total_viewers_includes_ended_rooms_043
     * @tc.desc      Verify totalViewers sums every room including ended broadcasts.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_total_viewers_includes_ended_rooms_043', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_total_viewers_includes_ended_rooms_043');
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      expect(center.totalViewers()).assertEqual(26895);
      expect(center.liveRooms().length).assertEqual(4);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0440
     * @tc.name      content_display_live_center_total_viewers_on_empty_center_is_zero_044
     * @tc.desc      Verify an empty center reports zero total viewers and no active rooms.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_total_viewers_on_empty_center_is_zero_044', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_total_viewers_on_empty_center_is_zero_044');
      let center: LiveCenter = new LiveCenter([]);
      expect(center.all().length).assertEqual(0);
      expect(center.liveRooms().length).assertEqual(0);
      expect(center.totalViewers()).assertEqual(0);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0450
     * @tc.name      content_display_live_center_by_goods_finds_ended_room_045
     * @tc.desc      Verify byGoods can locate a room even when that broadcast has ended.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_by_goods_finds_ended_room_045', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_by_goods_finds_ended_room_045');
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let found: LiveRoom | undefined = center.byGoods(5);
      expect(found !== undefined).assertTrue();
      if (found !== undefined) {
        expect(found.id).assertEqual(3);
        expect(found.live).assertFalse();
        expect(found.viewers).assertEqual(15300);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0460
     * @tc.name      content_display_live_center_by_goods_returns_undefined_for_unknown_046
     * @tc.desc      Verify byGoods returns undefined when no room carries the requested goods id.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_by_goods_returns_undefined_for_unknown_046', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_by_goods_returns_undefined_for_unknown_046');
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let found: LiveRoom | undefined = center.byGoods(99);
      expect(found === undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0470
     * @tc.name      content_display_live_center_by_goods_returns_first_match_047
     * @tc.desc      Verify byGoods returns the earliest matching room when goods ids repeat.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_live_center_by_goods_returns_first_match_047', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_by_goods_returns_first_match_047');
      let rooms: LiveRoom[] = [
        new LiveRoom(10, 'first', 'anchor-a', 100, 4),
        new LiveRoom(11, 'second', 'anchor-b', 900, 4)
      ];
      let center: LiveCenter = new LiveCenter(rooms);
      let found: LiveRoom | undefined = center.byGoods(4);
      expect(found !== undefined).assertTrue();
      if (found !== undefined) {
        expect(found.id).assertEqual(10);
        expect(found.title).assertEqual('first');
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0480
     * @tc.name      content_display_live_center_most_watched_prefers_highest_viewers_048
     * @tc.desc      Verify mostWatched selects the room with the largest audience across live states.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_most_watched_prefers_highest_viewers_048', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_most_watched_prefers_highest_viewers_048');
      let center: LiveCenter = new LiveCenter(LIVE_ROOMS);
      let best: LiveRoom | undefined = center.mostWatched();
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual(3);
        expect(best.viewers).assertEqual(15300);
        expect(best.live).assertFalse();
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0490
     * @tc.name      content_display_live_center_most_watched_on_empty_center_is_undefined_049
     * @tc.desc      Verify mostWatched returns undefined when the center holds no rooms.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL0
     */
    it('content_display_live_center_most_watched_on_empty_center_is_undefined_049', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_most_watched_on_empty_center_is_undefined_049');
      let center: LiveCenter = new LiveCenter([]);
      let best: LiveRoom | undefined = center.mostWatched();
      expect(best === undefined).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0500
     * @tc.name      content_display_live_center_most_watched_breaks_no_ties_silently_050
     * @tc.desc      Verify mostWatched returns the first room when all audiences are equal.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_live_center_most_watched_breaks_no_ties_silently_050', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_most_watched_breaks_no_ties_silently_050');
      let rooms: LiveRoom[] = [
        new LiveRoom(20, 'a', 'anchor-a', 500, 0),
        new LiveRoom(21, 'b', 'anchor-b', 500, 1)
      ];
      let center: LiveCenter = new LiveCenter(rooms);
      let best: LiveRoom | undefined = center.mostWatched();
      expect(best !== undefined).assertTrue();
      if (best !== undefined) {
        expect(best.id).assertEqual(20);
      }
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0510
     * @tc.name      content_display_comment_empty_user_is_not_masked_051
     * @tc.desc      Verify an empty user name is returned unchanged by maskedUser.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_comment_empty_user_is_not_masked_051', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_comment_empty_user_is_not_masked_051');
      let comment: Comment = new Comment('', 'anonymous feedback', 4);
      expect(comment.maskedUser()).assertEqual('');
      expect(comment.isPositive()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0520
     * @tc.name      content_display_detail_for_index_selects_expected_goods_052
     * @tc.desc      Verify detailFor builds the detail model from the product at the given index.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_detail_for_index_selects_expected_goods_052', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_detail_for_index_selects_expected_goods_052');
      let detail: DetailModel = detailFor(2);
      expect(detail.goods.id).assertEqual(PRODUCTS[2].id);
      expect(detail.goods.title).assertEqual(PRODUCTS[2].title);
      expect(detail.imageCount()).assertEqual(DETAIL_IMAGES.length);
      expect(detail.commentCount()).assertEqual(COMMENTS.length);
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0530
     * @tc.name      content_display_valuation_zero_original_price_stays_zero_053
     * @tc.desc      Verify discounting a zero original price keeps both final and saved amounts zero.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_valuation_zero_original_price_stays_zero_053', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_valuation_zero_original_price_stays_zero_053');
      let valuation: Valuation = new Valuation(new Money(0), 50);
      expect(valuation.finalPrice().cents()).assertEqual(0);
      expect(valuation.saved().cents()).assertEqual(0);
      expect(valuation.isDiscounted()).assertTrue();
    });

    /**
     * @tc.number    SUB_SAMPLE_ORANGE_SHOPPING_CONTENT_DISPLAY_0540
     * @tc.name      content_display_live_center_all_ended_rooms_have_no_active_list_054
     * @tc.desc      Verify a center with only ended rooms reports zero active rooms but keeps viewers.
     * @tc.size      MEDIUM
     * @tc.type      FUNCTION
     * @tc.level     LEVEL1
     */
    it('content_display_live_center_all_ended_rooms_have_no_active_list_054', 0, async () => {
      hilog.info(DOMAIN, TAG, '%{public}s',
        'CASE: content_display_live_center_all_ended_rooms_have_no_active_list_054');
      let rooms: LiveRoom[] = [
        new LiveRoom(30, 'a', 'anchor-a', 400, 0, false),
        new LiveRoom(31, 'b', 'anchor-b', 600, 1, false)
      ];
      let center: LiveCenter = new LiveCenter(rooms);
      expect(center.liveRooms().length).assertEqual(0);
      expect(center.totalViewers()).assertEqual(1000);
      expect(center.mostWatched() !== undefined).assertTrue();
    });
  });
}
