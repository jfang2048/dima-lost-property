# Live demonstration

Use the [short presentation](presentation.pptx) to introduce the problem and design. Then demonstrate **Loss → Item found → Suggested match → Verification → Closure** on the running app. Allow about six minutes for the walkthrough and one more minute for a negative case.

## Rehearsal setup

1. Start a newly seeded local data directory and run the API as shown in the [README](../README.md). Keep `DIMA_EMAIL_MODE=simulated` for repeatable rehearsals.
2. Run the same Flutter app on a phone emulator and a tablet emulator. Both should point to `http://10.0.2.2:8000` for the local API. Use distinct sessions so the passenger stays signed in while you switch between staff and operator on the second device. On one emulator, use the same sequence with sign-outs between roles.
3. Put the [synthetic backpack photo](demo-backpack.jpg) on the staff device. From the repository root, replace `STAFF_DEVICE_ID` with that device's serial from `adb devices`.

   ```bash
   adb -s STAFF_DEVICE_ID push docs/demo-backpack.jpg /sdcard/Download/dima-demo-backpack.jpg
   adb -s STAFF_DEVICE_ID shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/dima-demo-backpack.jpg
   ```

   Open the Downloads folder in the photo chooser if the image is absent from Recents. The image is fictional and was created with OpenAI ImageGen.
4. Sign in with the seeded accounts below. Each uses the demo password `DemoPass2026!`. Use the default synthetic accounts with simulated email.

| Device | Role | Account |
| --- | --- | --- |
| Phone | Passenger | `passenger@example.test` |
| Tablet | Staff, then operator | `staff@example.test`, then `operator@example.test` |
| Either | Second passenger for the privacy check | `passenger2@example.test` |

## Complete return

Use yesterday's date for the report and find. Select **Milano Centrale → Como S. Giovanni** and the **Bag** category in both forms.

| Stage | Action | What to show |
| --- | --- | --- |
| Loss | On the phone, open **Report loss**. Enter `Charcoal backpack with orange zipper`, approximate time **16:10**, and the private detail `Blue star inside the inner pocket`. Select **Submit report**. | The new case appears in **My cases** as **Open**. |
| Item found | On the tablet, open **Record item**. Enter `Charcoal backpack, orange zipper pull`, **16:18**, `Coach 2, window seat` and **Milano Centrale office**. Use **Choose photo** to attach the demo photo and select **Save item**. | Open **Inventory**, enter `backpack` in **Search inventory** and select **Search**. Open the stored record and photo as staff. |
| Suggested match | Use **Sign out** on the tablet and sign in as operator. Open the report from **Cases**. Expand the backpack under **Candidate matches**, choose **Contact passenger**, then **Send update**. | The matching journey and close times make this a candidate. The case moves to **Verifying ownership**. Expand the candidate to show **Contact email** and its status. |
| Verification | Give a fictional passenger response that identifies the blue star. Select **Verify ownership**. Enter `Passenger identified the blue star in the inner pocket` under **Private verification note** and `Collect at the Milano Centrale office, 09:00–17:00` under **Collection instructions**. Select **Save verification**. | On the phone, open **Case details** and use **Refresh status**. Show **Ready for collection** and the collection instructions. |
| Closure | On the tablet, select **Confirm return** after acting out the handover and confirm with **Close case**. Use **Refresh status** on the phone. | The case shows **Closed**. The report remains visible to its owner. |

Rotate the tablet in **Cases** to show the navigation rail and list/detail layout. On the phone, show bottom navigation in portrait. After choosing a photo, look for preparation progress. Use a larger synthetic image for a responsiveness check if the fixture processes too quickly to observe. Image preparation runs on a Dart isolate after the picker returns.

## Negative case and delivery evidence

- **Reject a match.** Before contacting the passenger about the backpack, optionally record a second bag on the same journey and date at **16:35**, with the public description `Plain black canvas tote`. Use a separate synthetic image or take a picture of a neutral test object. Review that candidate first, contact the fictional passenger and choose **Reject match**, then **Reject candidate**. Show that the report returns to **Open** and the backpack candidate is still available. Then finish the case with the backpack.
- **Passenger privacy.** Sign in as `passenger2@example.test` after closure and open **My cases**. With the new data directory, the screen shows **No cases yet**. Switch back to the owner and show the passenger-facing status and instructions. The backend tests exercise access to case data, inventory, staff photos and verification notes at the API.
- **Email.** In simulated mode, identify the result on screen as simulated. For a live provider demonstration, follow the README's Resend setup with a verified sender and an explicitly authorized test inbox. Check both the recorded provider outcome and the received message in that inbox. The backend test campaign covers failure and authorized retry separately.

See [testing.md](testing.md) for recorded runs and remaining gaps. See [design.md](design.md) for the architecture, matching rules and transition constraints.
