repo: rojcarranza/play-skillfully
branch: main

## Last sync
date: 2026-11-02T20:29:10Z

### Updated in this project
- Rebuilt the UI kit for direction B (Just me, band, church, band + church)
- New groups components: ChoiceCard, GroupTag, GroupChips, DateRow, SetHeader, FreeSongsMeter, PlusSheet, LeaveSheet
- Evergreen palette restored; lime + orange accents and Bricolage titles kept
- Stage mode runs across sets

## Screen map
| Screen (PRD 7.3) | Project file | Repo files |
|---|---|---|
| 1 Welcome, 2 How will you play?, 3 Create a church, 4 Join a group, 5 Invite, 24 Start your band | ui_kits/ios/WelcomeScreen.jsx | docs/redesign/wireframe.html, docs/DESIGN-BRIEF.md |
| 6 This Sunday | ui_kits/ios/SundayScreen.jsx | docs/PRD.md §7.3 |
| 25 Practice, 26 Next gig, 27 Lineup | ui_kits/ios/HomeScreens.jsx | docs/redesign/wireframe.html |
| 9 Stage mode | ui_kits/ios/StageScreen.jsx | docs/PRD.md §7.3 |
| 10 Library and Add song | ui_kits/ios/LibraryScreen.jsx | docs/redesign/wireframe.html |
| 11 Song chart | ui_kits/ios/SongScreen.jsx | docs/PRD.md §7.3 |
| 15–17 Tools | ui_kits/ios/ToolsScreen.jsx | docs/PRD.md §7.3 |
| 18 Feed, 20 Schedule, 21 Members (church) | ui_kits/ios/TeamScreen.jsx, ScheduleView.jsx | docs/PRD.md §7.3 |
| 18/20/21 band, 32 Groups, 33 Leave | ui_kits/ios/GroupsScreen.jsx | docs/redesign/wireframe.html |
| 22 Settings, 34 Plus | ui_kits/ios/SettingsScreen.jsx, components/groups/PlusSheet.jsx | docs/DESIGN-BRIEF.md |
| 31 Combine songs | ui_kits/ios/MergeScreen.jsx | docs/PRD.md §7.3 |
| iPad sidebar | ui_kits/ios/IPadApp.jsx | docs/DESIGN-BRIEF.md §6 |

## Sync history
- 2026-10-27 · rojcarranza/praise-everywhere (docs only): first build as Praise Everywhere
