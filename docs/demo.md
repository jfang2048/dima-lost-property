# Live demonstration

Use the [short presentation](presentation.pptx) to introduce the problem and design. Then demonstrate **Loss → Item found → Suggested match → Verification → Closure** on the running app. Allow about six minutes for the walkthrough and one more minute for a negative case.

## Rehearsal setup

Start one Android emulator and run `./dima demo` from the repository root for the classroom demo. The command starts the API with a fresh case database and simulated email, copies the synthetic photo to Photos and launches the app. Switch accounts using **Sign out**.

For a second emulator, keep the first demo session running and launch `./dima app SECOND_DEVICE_ID` in another terminal. If staff uses the second device, copy the photo to it:

```bash
adb -s SECOND_DEVICE_ID push app/assets/demo-backpack.jpg /sdcard/Download/dima-demo-backpack.jpg
adb -s SECOND_DEVICE_ID shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/dima-demo-backpack.jpg
```

Open Downloads in the photo chooser if the photo is absent from Recents. The [synthetic photo](../app/assets/demo-backpack.jpg) was created with OpenAI ImageGen. Every default account uses the password `DemoPass2026!`. [Setup and troubleshooting](../README.md)

| Device | Role | Account |
| --- | --- | --- |
| Phone | Passenger | `passenger@example.test` |
| Tablet | Staff, then operator | `staff@example.test`, then `operator@example.test` |
| Either | Second passenger for the privacy check | `passenger2@example.test` |

For a browser rehearsal, run `./dima web`, open the printed preview URL and use the same accounts. On the staff form choose the photo file from the repository. Use a phone-width viewport for bottom navigation and a wider viewport for the rail and split details.

## Complete return

Use yesterday's date for the report and find. Select **Milano Centrale → Como S. Giovanni** and **Bag** in both forms. The red header band identifies the active screen and the form headings identify the fields for each task.

| Stage | Action | What to show |
| --- | --- | --- |
| Loss | On the phone, open **Report loss**. Enter `Charcoal backpack with orange zipper`, approximate time **16:10**, and the private detail `Blue star inside the inner pocket`. Select **Submit report**. | The new case appears in **My cases** as **Open**. |
| Item found | On the tablet, open **Record item**. Enter `Charcoal backpack, orange zipper pull`, **16:18**, `Coach 2, window seat` and **Milano Centrale office**. Use **Choose photo** to attach the demo photo and select **Save item**. | Open **Inventory**, enter `backpack` in **Search inventory** and select **Search**. Open the stored record and photo as staff. |
| Suggested match | Use **Sign out** on the tablet and sign in as operator. Open the report from **Cases**. Expand the backpack under **Candidate matches**. Use **Enlarge photo** to inspect a distinguishing mark, then close the viewer. Choose **Contact passenger**, then **Send update**. | The matching journey and close times make this a candidate. The case moves to **Verifying ownership**. Expand the candidate to show **Contact email** and its status. |
| Verification | Give a fictional passenger response that identifies the blue star. Select **Verify ownership**. Enter `Passenger identified the blue star in the inner pocket` under **Private verification note** and `Collect at the Milano Centrale office, 09:00–17:00` under **Collection instructions**. Select **Save verification**. | On the phone, open **Case details** and use **Refresh status**. Show **Ready for collection** and the collection instructions. |
| Closure | On the tablet, select **Confirm return** after acting out the handover and confirm with **Close case**. Use **Refresh status** on the phone. | The case shows **Closed**. In **Case history**, show the report, review, collection and closure milestones. |

Before contacting the passenger, open the passenger's case and use **Edit report details** to correct its description. Leave the replacement clue blank to keep the original. Copy the case reference from the same screen and paste it into **Search cases** on the operator device. Point out the count of candidates waiting for review. On either intake form, **Find by line or station** can locate the synthetic journey using `Como`. When the passenger sees **Ready for collection**, show **Copy collection instructions**.

With a case selected, resize across 600 logical pixels to show the same case in the standalone detail and in the rail layout. On the phone, show bottom navigation in portrait, then open a case and read its status label and history. After choosing a photo, look for preparation progress. Use a larger synthetic image for a responsiveness check if the fixture processes too quickly to observe. Image preparation runs on a Dart isolate after the picker returns.

To show where the public journey choices come from, run `./dima transit refresh` before starting the demo. Select S3 or R17 on the report form and show the schedule date. Return to the original synthetic journey for the scripted workflow so a rehearsal can run offline after setup. [Data sources and attribution](data-sources.md)

## Negative case and delivery evidence

- **Keep a draft while checking a list.** Enter a description, switch to **My cases**, then return to **Report loss**. The description stays in place. Staff can do the same check with the selected photo and **Inventory**.
- **Reject a match.** Before contacting the passenger about the backpack, optionally record a second bag on the same journey and date at **16:35**, with the public description `Plain black canvas tote`. Use a separate synthetic image or take a picture of a neutral test object. On the tote candidate choose **Reject match**, then **Reject candidate**. Show that the case stays **Open**, the tote has no email outcome and the backpack candidate is still available. Then finish the case with the backpack.
- **Passenger privacy.** Sign in as `passenger2@example.test` after closure and open **My cases**. With the new data directory, the screen shows **No cases yet**. Switch back to the owner and show the passenger-facing status and instructions. The backend tests exercise access to case data, inventory, staff photos and verification notes at the API.
- **Email.** In simulated mode, identify the result on screen as simulated. For a live provider demonstration, follow the README's Resend setup with a verified sender and an explicitly authorized test inbox. Check both the recorded provider outcome and the received message in that inbox. The backend test campaign covers failure and authorized retry separately.

See [testing.md](testing.md) for recorded runs and remaining gaps. See [design.md](design.md) for the architecture, matching rules and transition constraints.
