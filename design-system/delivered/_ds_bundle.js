/* @ds-bundle: {"format":4,"namespace":"PraiseLineupDesignSystem_3c8864","components":[{"name":"Avatar","sourcePath":"components/core/Avatar.jsx"},{"name":"Badge","sourcePath":"components/core/Badge.jsx"},{"name":"Button","sourcePath":"components/core/Button.jsx"},{"name":"Card","sourcePath":"components/core/Card.jsx"},{"name":"Icon","sourcePath":"components/core/Icon.jsx"},{"name":"IconButton","sourcePath":"components/core/IconButton.jsx"},{"name":"PostCard","sourcePath":"components/feed/PostCard.jsx"},{"name":"Banner","sourcePath":"components/feedback/Banner.jsx"},{"name":"ProgressRing","sourcePath":"components/feedback/ProgressRing.jsx"},{"name":"SearchField","sourcePath":"components/forms/SearchField.jsx"},{"name":"SegmentedControl","sourcePath":"components/forms/SegmentedControl.jsx"},{"name":"Stepper","sourcePath":"components/forms/Stepper.jsx"},{"name":"Switch","sourcePath":"components/forms/Switch.jsx"},{"name":"TextField","sourcePath":"components/forms/TextField.jsx"},{"name":"ChoiceCard","sourcePath":"components/groups/ChoiceCard.jsx"},{"name":"DateRow","sourcePath":"components/groups/DateRow.jsx"},{"name":"FreeSongsMeter","sourcePath":"components/groups/FreeSongsMeter.jsx"},{"name":"GroupChips","sourcePath":"components/groups/GroupChips.jsx"},{"name":"GroupTag","sourcePath":"components/groups/GroupTag.jsx"},{"name":"LeaveSheet","sourcePath":"components/groups/LeaveSheet.jsx"},{"name":"PlusSheet","sourcePath":"components/groups/PlusSheet.jsx"},{"name":"SetHeader","sourcePath":"components/groups/SetHeader.jsx"},{"name":"ListGroup","sourcePath":"components/lists/ListGroup.jsx"},{"name":"ListRow","sourcePath":"components/lists/ListRow.jsx"},{"name":"SongRow","sourcePath":"components/lists/SongRow.jsx"},{"name":"BeatLights","sourcePath":"components/music/BeatLights.jsx"},{"name":"ChordChart","sourcePath":"components/music/ChordChart.jsx"},{"name":"ChordDiagram","sourcePath":"components/music/ChordDiagram.jsx"},{"name":"KeyPicker","sourcePath":"components/music/KeyPicker.jsx"},{"name":"MetronomeBar","sourcePath":"components/music/MetronomeBar.jsx"},{"name":"ReadyCheck","sourcePath":"components/music/ReadyCheck.jsx"},{"name":"TempoPanel","sourcePath":"components/music/TempoPanel.jsx"},{"name":"NavBar","sourcePath":"components/navigation/NavBar.jsx"},{"name":"Sheet","sourcePath":"components/navigation/Sheet.jsx"},{"name":"TabBar","sourcePath":"components/navigation/TabBar.jsx"}],"sourceHashes":{"components/core/Avatar.jsx":"3bccdd31b9d7","components/core/Badge.jsx":"1fd027e57de6","components/core/Button.jsx":"2e53c2866083","components/core/Card.jsx":"1ee1f181bc8b","components/core/Icon.jsx":"1a077db57be5","components/core/IconButton.jsx":"d2f172d5e402","components/core/iconData.js":"ba6cdbce378a","components/feed/PostCard.jsx":"135f304fb4d0","components/feedback/Banner.jsx":"b9b71e8247e7","components/feedback/ProgressRing.jsx":"ba44b55dce76","components/forms/SearchField.jsx":"6aea76dd3253","components/forms/SegmentedControl.jsx":"8b173bb40558","components/forms/Stepper.jsx":"27c6d9fc141a","components/forms/Switch.jsx":"0b2395c8c4cb","components/forms/TextField.jsx":"3b25ba333707","components/groups/ChoiceCard.jsx":"88055ee19ba2","components/groups/DateRow.jsx":"6055a3be4050","components/groups/FreeSongsMeter.jsx":"c5879a00665f","components/groups/GroupChips.jsx":"b71cae770b6e","components/groups/GroupTag.jsx":"1e1cd5d72f0e","components/groups/LeaveSheet.jsx":"c5eb0efb7196","components/groups/PlusSheet.jsx":"80648405289f","components/groups/SetHeader.jsx":"cf233466d2d6","components/lists/ListGroup.jsx":"d0e61a3f3887","components/lists/ListRow.jsx":"148cef02898c","components/lists/SongRow.jsx":"4c3e920ba0fd","components/music/BeatLights.jsx":"6c95ec1c46aa","components/music/ChordChart.jsx":"4299ea9b7cb5","components/music/ChordDiagram.jsx":"ead6e295aef0","components/music/KeyPicker.jsx":"0938dab6af72","components/music/MetronomeBar.jsx":"4de4fb60c146","components/music/ReadyCheck.jsx":"e2ff2e485ea5","components/music/TempoPanel.jsx":"735aacbbc0af","components/navigation/NavBar.jsx":"520bc510b3e6","components/navigation/Sheet.jsx":"64a626a1b432","components/navigation/TabBar.jsx":"e4bee598238f","ui_kits/ios/App.jsx":"d5cebb104069","ui_kits/ios/ClickHooks.jsx":"264383293602","ui_kits/ios/GroupsScreen.jsx":"471a50467403","ui_kits/ios/HomeScreens.jsx":"e968a149cdbb","ui_kits/ios/IPadApp.jsx":"eaf72646e71b","ui_kits/ios/LibraryScreen.jsx":"d00dd069b062","ui_kits/ios/MergeScreen.jsx":"1df28819e6a0","ui_kits/ios/ScheduleView.jsx":"265973251080","ui_kits/ios/SettingsScreen.jsx":"c255f103217b","ui_kits/ios/SongScreen.jsx":"94b133af0bd6","ui_kits/ios/StageScreen.jsx":"052b544162db","ui_kits/ios/SundayScreen.jsx":"cd9d74b9cb0a","ui_kits/ios/TeamScreen.jsx":"17914b3d72d0","ui_kits/ios/ToolsScreen.jsx":"dec2398ec8c3","ui_kits/ios/WelcomeScreen.jsx":"d6d65b98fd7c","ui_kits/ios/data.js":"f1d2201c2d6d","ui_kits/ios/ios-frame.jsx":"24642b887be3"},"inlinedExternals":[],"unexposedExports":[{"name":"iconData","sourcePath":"components/core/iconData.js"},{"name":"tempoName","sourcePath":"components/music/TempoPanel.jsx"}]} */

(() => {

const __ds_ns = (window.PraiseLineupDesignSystem_3c8864 = window.PraiseLineupDesignSystem_3c8864 || {});

const __ds_scope = {};

(__ds_ns.__errors = __ds_ns.__errors || []);

// components/core/Card.jsx
try { (() => {
function Card({
  variant = 'elevated',
  padding = 16,
  onClick,
  children,
  style
}) {
  const [pressed, setPressed] = React.useState(false);
  const v = {
    elevated: {
      bg: 'var(--surface-card)',
      sh: 'var(--shadow-card)',
      bd: 'none'
    },
    tint: {
      bg: 'var(--surface-tint)',
      sh: 'none',
      bd: 'none'
    },
    outline: {
      bg: 'transparent',
      sh: 'none',
      bd: 'inset 0 0 0 1px var(--border-strong)'
    }
  }[variant];
  return /*#__PURE__*/React.createElement("div", {
    onClick: onClick,
    onPointerDown: onClick ? () => setPressed(true) : undefined,
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      background: v.bg,
      borderRadius: 'var(--radius-card)',
      boxShadow: v.bd !== 'none' ? v.bd : v.sh,
      padding,
      cursor: onClick ? 'pointer' : undefined,
      transform: pressed ? 'scale(.985)' : 'none',
      transition: 'transform var(--dur-fast) var(--ease-out)',
      ...style
    }
  }, children);
}
Object.assign(__ds_scope, { Card });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/Card.jsx", error: String((e && e.message) || e) }); }

// components/core/iconData.js
try { (() => {
// Generated from assets/icons/*.svg (Lucide 0.460.0, ISC; metronome from Tabler Icons, MIT), metadata stripped. Do not edit by hand.
const iconData = {"download":{"vb":"0 0 24 24","body":"<path d=\"M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4\"></path><polyline points=\"7 10 12 15 17 10\"></polyline><line x1=\"12\" x2=\"12\" y1=\"15\" y2=\"3\"></line>"},"camera":{"vb":"0 0 24 24","body":"<path d=\"M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3z\"></path><circle cx=\"12\" cy=\"13\" r=\"3\"></circle>"},"file-text":{"vb":"0 0 24 24","body":"<path d=\"M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z\"></path><path d=\"M14 2v4a2 2 0 0 0 2 2h4\"></path><path d=\"M10 9H8\"></path><path d=\"M16 13H8\"></path><path d=\"M16 17H8\"></path>"},"image":{"vb":"0 0 24 24","body":"<rect width=\"18\" height=\"18\" x=\"3\" y=\"3\" rx=\"2\" ry=\"2\"></rect><circle cx=\"9\" cy=\"9\" r=\"2\"></circle><path d=\"m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21\"></path>"},
  "a-arrow-down": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M3.5 13h6\"></path><path d=\"m2 16 4.5-9 4.5 9\"></path><path d=\"M18 7v9\"></path><path d=\"m14 12 4 4 4-4\"></path>"
  },
  "a-arrow-up": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M3.5 13h6\"></path><path d=\"m2 16 4.5-9 4.5 9\"></path><path d=\"M18 16V7\"></path><path d=\"m14 11 4-4 4 4\"></path>"
  },
  "apple": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 20.94c1.5 0 2.75 1.06 4 1.06 3 0 6-8 6-12.22A4.91 4.91 0 0 0 17 5c-2.22 0-4 1.44-5 2-1-.56-2.78-2-5-2a4.9 4.9 0 0 0-5 4.78C2 14 5 22 8 22c1.25 0 2.5-1.06 4-1.06Z\"></path><path d=\"M10 2c1 .5 2 2 2 5\"></path>"
  },
  "arrow-down-to-line": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 17V3\"></path><path d=\"m6 11 6 6 6-6\"></path><path d=\"M19 21H5\"></path>"
  },
  "audio-lines": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M2 10v3\"></path><path d=\"M6 6v11\"></path><path d=\"M10 3v18\"></path><path d=\"M14 8v7\"></path><path d=\"M18 5v13\"></path><path d=\"M22 10v3\"></path>"
  },
  "battery-full": {
    "vb": "0 0 24 24",
    "body": "<rect width=\"16\" height=\"10\" x=\"2\" y=\"7\" rx=\"2\" ry=\"2\"></rect><line x1=\"22\" x2=\"22\" y1=\"11\" y2=\"13\"></line><line x1=\"6\" x2=\"6\" y1=\"11\" y2=\"13\"></line><line x1=\"10\" x2=\"10\" y1=\"11\" y2=\"13\"></line><line x1=\"14\" x2=\"14\" y1=\"11\" y2=\"13\"></line>"
  },
  "bell": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9\"></path><path d=\"M10.3 21a1.94 1.94 0 0 0 3.4 0\"></path>"
  },
  "book-open": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 7v14\"></path><path d=\"M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z\"></path>"
  },
  "calendar-check": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M8 2v4\"></path><path d=\"M16 2v4\"></path><rect width=\"18\" height=\"18\" x=\"3\" y=\"4\" rx=\"2\"></rect><path d=\"M3 10h18\"></path><path d=\"m9 16 2 2 4-4\"></path>"
  },
  "calendar-x": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M8 2v4\"></path><path d=\"M16 2v4\"></path><rect width=\"18\" height=\"18\" x=\"3\" y=\"4\" rx=\"2\"></rect><path d=\"M3 10h18\"></path><path d=\"m14 14-4 4\"></path><path d=\"m10 14 4 4\"></path>"
  },
  "calendar": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M8 2v4\"></path><path d=\"M16 2v4\"></path><rect width=\"18\" height=\"18\" x=\"3\" y=\"4\" rx=\"2\"></rect><path d=\"M3 10h18\"></path>"
  },
  "check": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M20 6 9 17l-5-5\"></path>"
  },
  "chevron-down": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m6 9 6 6 6-6\"></path>"
  },
  "chevron-left": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m15 18-6-6 6-6\"></path>"
  },
  "chevron-right": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m9 18 6-6-6-6\"></path>"
  },
  "chevron-up": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m18 15-6-6-6 6\"></path>"
  },
  "church": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M10 9h4\"></path><path d=\"M12 7v5\"></path><path d=\"M14 22v-4a2 2 0 0 0-4 0v4\"></path><path d=\"M18 22V5.618a1 1 0 0 0-.553-.894l-4.553-2.277a2 2 0 0 0-1.788 0L6.553 4.724A1 1 0 0 0 6 5.618V22\"></path><path d=\"m18 7 3.447 1.724a1 1 0 0 1 .553.894V20a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9.618a1 1 0 0 1 .553-.894L6 7\"></path>"
  },
  "circle-alert": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"10\"></circle><line x1=\"12\" x2=\"12\" y1=\"8\" y2=\"12\"></line><line x1=\"12\" x2=\"12.01\" y1=\"16\" y2=\"16\"></line>"
  },
  "circle-check": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"10\"></circle><path d=\"m9 12 2 2 4-4\"></path>"
  },
  "circle-x": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"10\"></circle><path d=\"m15 9-6 6\"></path><path d=\"m9 9 6 6\"></path>"
  },
  "circle": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"10\"></circle>"
  },
  "clipboard-paste": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M15 2H9a1 1 0 0 0-1 1v2c0 .6.4 1 1 1h6c.6 0 1-.4 1-1V3c0-.6-.4-1-1-1Z\"></path><path d=\"M8 4H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2M16 4h2a2 2 0 0 1 2 2v2M11 14h10\"></path><path d=\"m17 10 4 4-4 4\"></path>"
  },
  "clock": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"10\"></circle><polyline points=\"12 6 12 12 16 14\"></polyline>"
  },
  "cloud-off": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m2 2 20 20\"></path><path d=\"M5.782 5.782A7 7 0 0 0 9 19h8.5a4.5 4.5 0 0 0 1.307-.193\"></path><path d=\"M21.532 16.5A4.5 4.5 0 0 0 17.5 10h-1.79A7.008 7.008 0 0 0 10 5.07\"></path>"
  },
  "dot": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12.1\" cy=\"12.1\" r=\"1\"></circle>"
  },
  "drum": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m2 2 8 8\"></path><path d=\"m22 2-8 8\"></path><ellipse cx=\"12\" cy=\"9\" rx=\"10\" ry=\"5\"></ellipse><path d=\"M7 13.4v7.9\"></path><path d=\"M12 14v8\"></path><path d=\"M17 13.4v7.9\"></path><path d=\"M2 9v8a10 5 0 0 0 20 0V9\"></path>"
  },
  "ellipsis": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"1\"></circle><circle cx=\"19\" cy=\"12\" r=\"1\"></circle><circle cx=\"5\" cy=\"12\" r=\"1\"></circle>"
  },
  "file-down": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z\"></path><path d=\"M14 2v4a2 2 0 0 0 2 2h4\"></path><path d=\"M12 18v-6\"></path><path d=\"m9 15 3 3 3-3\"></path>"
  },
  "file-music": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M10.5 22H18a2 2 0 0 0 2-2V7l-5-5H6a2 2 0 0 0-2 2v10.4\"></path><path d=\"M14 2v4a2 2 0 0 0 2 2h4\"></path><path d=\"M8 20v-7l3 1.25\"></path><circle cx=\"6\" cy=\"20\" r=\"2\"></circle>"
  },
  "flag": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M4 15s1-1 4-1 5 2 8 2 4-1 4-1V3s-1 1-4 1-5-2-8-2-4 1-4 1z\"></path><line x1=\"4\" x2=\"4\" y1=\"22\" y2=\"15\"></line>"
  },
  "guitar": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m11.9 12.1 4.514-4.514\"></path><path d=\"M20.1 2.3a1 1 0 0 0-1.4 0l-1.114 1.114A2 2 0 0 0 17 4.828v1.344a2 2 0 0 1-.586 1.414A2 2 0 0 1 17.828 7h1.344a2 2 0 0 0 1.414-.586L21.7 5.3a1 1 0 0 0 0-1.4z\"></path><path d=\"m6 16 2 2\"></path><path d=\"M8.2 9.9C8.7 8.8 9.8 8 11 8c2.8 0 5 2.2 5 5 0 1.2-.8 2.3-1.9 2.8l-.9.4A2 2 0 0 0 12 18a4 4 0 0 1-4 4c-3.3 0-6-2.7-6-6a4 4 0 0 1 4-4 2 2 0 0 0 1.8-1.2z\"></path><circle cx=\"11.5\" cy=\"12.5\" r=\".5\" fill=\"currentColor\"></circle>"
  },
  "hand-heart": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M11 14h2a2 2 0 1 0 0-4h-3c-.6 0-1.1.2-1.4.6L3 16\"></path><path d=\"m7 20 1.6-1.4c.3-.4.8-.6 1.4-.6h4c1.1 0 2.1-.4 2.8-1.2l4.6-4.4a2 2 0 0 0-2.75-2.91l-4.2 3.9\"></path><path d=\"m2 15 6 6\"></path><path d=\"M19.5 8.5c.7-.7 1.5-1.6 1.5-2.7A2.73 2.73 0 0 0 16 4a2.78 2.78 0 0 0-5 1.8c0 1.2.8 2 1.5 2.8L16 12Z\"></path>"
  },
  "house": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8\"></path><path d=\"M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z\"></path>"
  },
  "info": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"10\"></circle><path d=\"M12 16v-4\"></path><path d=\"M12 8h.01\"></path>"
  },
  "layers": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83Z\"></path><path d=\"m22 17.65-9.17 4.16a2 2 0 0 1-1.66 0L2 17.65\"></path><path d=\"m22 12.65-9.17 4.16a2 2 0 0 1-1.66 0L2 12.65\"></path>"
  },
  "library-big": {
    "vb": "0 0 24 24",
    "body": "<rect width=\"8\" height=\"18\" x=\"3\" y=\"3\" rx=\"1\"></rect><path d=\"M7 3v18\"></path><path d=\"M20.4 18.9c.2.5-.1 1.1-.6 1.3l-1.9.7c-.5.2-1.1-.1-1.3-.6L11.1 5.1c-.2-.5.1-1.1.6-1.3l1.9-.7c.5-.2 1.1.1 1.3.6Z\"></path>"
  },
  "list-music": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M21 15V6\"></path><path d=\"M18.5 18a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5Z\"></path><path d=\"M12 12H3\"></path><path d=\"M16 6H3\"></path><path d=\"M12 18H3\"></path>"
  },
  "lock": {
    "vb": "0 0 24 24",
    "body": "<rect width=\"18\" height=\"11\" x=\"3\" y=\"11\" rx=\"2\" ry=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path>"
  },
  "maximize-2": {
    "vb": "0 0 24 24",
    "body": "<polyline points=\"15 3 21 3 21 9\"></polyline><polyline points=\"9 21 3 21 3 15\"></polyline><line x1=\"21\" x2=\"14\" y1=\"3\" y2=\"10\"></line><line x1=\"3\" x2=\"10\" y1=\"21\" y2=\"14\"></line>"
  },
  "megaphone": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m3 11 18-5v12L3 14v-3z\"></path><path d=\"M11.6 16.8a3 3 0 1 1-5.8-1.6\"></path>"
  },
  "metronome": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M14.153 8.188l-.72 -3.236a2.493 2.493 0 0 0 -4.867 0l-3.025 13.614a2 2 0 0 0 1.952 2.434h7.014a2 2 0 0 0 1.952 -2.434l-.524 -2.357m-4.935 1.791l9 -13\"></path><path d=\"M20 5m-1 0a1 1 0 1 0 2 0a1 1 0 1 0 -2 0\"></path>"
  },
  "mic-vocal": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m11 7.601-5.994 8.19a1 1 0 0 0 .1 1.298l.817.818a1 1 0 0 0 1.314.087L15.09 12\"></path><path d=\"M16.5 21.174C15.5 20.5 14.372 20 13 20c-2.058 0-3.928 2.356-6 2-2.072-.356-2.775-3.369-1.5-4.5\"></path><circle cx=\"16\" cy=\"7\" r=\"5\"></circle>"
  },
  "minimize-2": {
    "vb": "0 0 24 24",
    "body": "<polyline points=\"4 14 10 14 10 20\"></polyline><polyline points=\"20 10 14 10 14 4\"></polyline><line x1=\"14\" x2=\"21\" y1=\"10\" y2=\"3\"></line><line x1=\"3\" x2=\"10\" y1=\"21\" y2=\"14\"></line>"
  },
  "minus": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M5 12h14\"></path>"
  },
  "moon-star": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9\"></path><path d=\"M20 3v4\"></path><path d=\"M22 5h-4\"></path>"
  },
  "moon": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z\"></path>"
  },
  "music-2": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"8\" cy=\"18\" r=\"4\"></circle><path d=\"M12 18V2l7 4\"></path>"
  },
  "music": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle>"
  },
  "pause": {
    "vb": "0 0 24 24",
    "body": "<rect x=\"14\" y=\"4\" width=\"4\" height=\"16\" rx=\"1\"></rect><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\" rx=\"1\"></rect>"
  },
  "pencil-line": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 20h9\"></path><path d=\"M16.376 3.622a1 1 0 0 1 3.002 3.002L7.368 18.635a2 2 0 0 1-.855.506l-2.872.838a.5.5 0 0 1-.62-.62l.838-2.872a2 2 0 0 1 .506-.854z\"></path><path d=\"m15 5 3 3\"></path>"
  },
  "pencil": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z\"></path><path d=\"m15 5 4 4\"></path>"
  },
  "piano": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M18.5 8c-1.4 0-2.6-.8-3.2-2A6.87 6.87 0 0 0 2 9v11a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-8.5C22 9.6 20.4 8 18.5 8\"></path><path d=\"M2 14h20\"></path><path d=\"M6 14v4\"></path><path d=\"M10 14v4\"></path><path d=\"M14 14v4\"></path><path d=\"M18 14v4\"></path>"
  },
  "pin": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 17v5\"></path><path d=\"M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z\"></path>"
  },
  "play": {
    "vb": "0 0 24 24",
    "body": "<polygon points=\"6 3 20 12 6 21 6 3\"></polygon>"
  },
  "plus": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M5 12h14\"></path><path d=\"M12 5v14\"></path>"
  },
  "presentation": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M2 3h20\"></path><path d=\"M21 3v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V3\"></path><path d=\"m7 21 5-5 5 5\"></path>"
  },
  "repeat-2": {
    "vb": "0 0 24 24",
    "body": "<path d=\"m2 9 3-3 3 3\"></path><path d=\"M13 18H7a2 2 0 0 1-2-2V6\"></path><path d=\"m22 15-3 3-3-3\"></path><path d=\"M11 6h6a2 2 0 0 1 2 2v10\"></path>"
  },
  "rotate-ccw": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8\"></path><path d=\"M3 3v5h5\"></path>"
  },
  "scroll-text": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M15 12h-5\"></path><path d=\"M15 8h-5\"></path><path d=\"M19 17V5a2 2 0 0 0-2-2H4\"></path><path d=\"M8 21h12a2 2 0 0 0 2-2v-1a1 1 0 0 0-1-1H11a1 1 0 0 0-1 1v1a2 2 0 1 1-4 0V5a2 2 0 1 0-4 0v2a1 1 0 0 0 1 1h3\"></path>"
  },
  "search": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"11\" cy=\"11\" r=\"8\"></circle><path d=\"m21 21-4.3-4.3\"></path>"
  },
  "settings": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z\"></path><circle cx=\"12\" cy=\"12\" r=\"3\"></circle>"
  },
  "share": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8\"></path><polyline points=\"16 6 12 2 8 6\"></polyline><line x1=\"12\" x2=\"12\" y1=\"2\" y2=\"15\"></line>"
  },
  "skip-back": {
    "vb": "0 0 24 24",
    "body": "<polygon points=\"19 20 9 12 19 4 19 20\"></polygon><line x1=\"5\" x2=\"5\" y1=\"19\" y2=\"5\"></line>"
  },
  "skip-forward": {
    "vb": "0 0 24 24",
    "body": "<polygon points=\"5 4 15 12 5 20 5 4\"></polygon><line x1=\"19\" x2=\"19\" y1=\"5\" y2=\"19\"></line>"
  },
  "sparkles": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M9.937 15.5A2 2 0 0 0 8.5 14.063l-6.135-1.582a.5.5 0 0 1 0-.962L8.5 9.936A2 2 0 0 0 9.937 8.5l1.582-6.135a.5.5 0 0 1 .963 0L14.063 8.5A2 2 0 0 0 15.5 9.937l6.135 1.581a.5.5 0 0 1 0 .964L15.5 14.063a2 2 0 0 0-1.437 1.437l-1.582 6.135a.5.5 0 0 1-.963 0z\"></path><path d=\"M20 3v4\"></path><path d=\"M22 5h-4\"></path><path d=\"M4 17v2\"></path><path d=\"M5 18H3\"></path>"
  },
  "square-pen": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7\"></path><path d=\"M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z\"></path>"
  },
  "square": {
    "vb": "0 0 24 24",
    "body": "<rect width=\"18\" height=\"18\" x=\"3\" y=\"3\" rx=\"2\"></rect>"
  },
  "sticky-note": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M16 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8Z\"></path><path d=\"M15 3v4a2 2 0 0 0 2 2h4\"></path>"
  },
  "sun": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"12\" cy=\"12\" r=\"4\"></circle><path d=\"M12 2v2\"></path><path d=\"M12 20v2\"></path><path d=\"m4.93 4.93 1.41 1.41\"></path><path d=\"m17.66 17.66 1.41 1.41\"></path><path d=\"M2 12h2\"></path><path d=\"M20 12h2\"></path><path d=\"m6.34 17.66-1.41 1.41\"></path><path d=\"m19.07 4.93-1.41 1.41\"></path>"
  },
  "ticket": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M2 9a3 3 0 0 1 0 6v2a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-2a3 3 0 0 1 0-6V7a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2Z\"></path><path d=\"M13 5v2\"></path><path d=\"M13 17v2\"></path><path d=\"M13 11v2\"></path>"
  },
  "type": {
    "vb": "0 0 24 24",
    "body": "<polyline points=\"4 7 4 4 20 4 20 7\"></polyline><line x1=\"9\" x2=\"15\" y1=\"20\" y2=\"20\"></line><line x1=\"12\" x2=\"12\" y1=\"4\" y2=\"20\"></line>"
  },
  "undo-2": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M9 14 4 9l5-5\"></path><path d=\"M4 9h10.5a5.5 5.5 0 0 1 5.5 5.5a5.5 5.5 0 0 1-5.5 5.5H11\"></path>"
  },
  "user-round-x": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M2 21a8 8 0 0 1 11.873-7\"></path><circle cx=\"10\" cy=\"8\" r=\"5\"></circle><path d=\"m17 17 5 5\"></path><path d=\"m22 17-5 5\"></path>"
  },
  "user": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2\"></path><circle cx=\"12\" cy=\"7\" r=\"4\"></circle>"
  },
  "users-round": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M18 21a8 8 0 0 0-16 0\"></path><circle cx=\"10\" cy=\"8\" r=\"5\"></circle><path d=\"M22 20c0-3.37-2-6.5-4-8a5 5 0 0 0-.45-8.3\"></path>"
  },
  "users": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2\"></path><circle cx=\"9\" cy=\"7\" r=\"4\"></circle><path d=\"M22 21v-2a4 4 0 0 0-3-3.87\"></path><path d=\"M16 3.13a4 4 0 0 1 0 7.75\"></path>"
  },
  "wifi": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M12 20h.01\"></path><path d=\"M2 8.82a15 15 0 0 1 20 0\"></path><path d=\"M5 12.859a10 10 0 0 1 14 0\"></path><path d=\"M8.5 16.429a5 5 0 0 1 7 0\"></path>"
  },
  "x": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M18 6 6 18\"></path><path d=\"m6 6 12 12\"></path>"
  },
  "ukulele": {
    "vb": "0 0 24 24",
    "body": "<circle cx=\"9\" cy=\"15\" r=\"6\"></circle><circle cx=\"9\" cy=\"15\" r=\"1.5\"></circle><path d=\"m13.5 10.5 3.5-3.5\"></path><circle cx=\"19\" cy=\"5\" r=\"2\"></circle>"
  },
  "bass": {
    "vb": "0 0 24 24",
    "body": "<path d=\"M6 13.5c1.5-1.5 3.5-1.5 5 0l1 1c1 1 1 2.5 0 4l-2 2.5c-1.5 1.5-4.5 1.5-6.5 0S2 17 4 15z\"></path><path d=\"m5.5 16.5 3-3\"></path><path d=\"m12 13 7.5-7.5m-5.5 8.5 7.5-7.5\"></path><path d=\"m19 2 3 3-2.5 2.5-3-3z\"></path>"
  }
};
Object.assign(__ds_scope, { iconData });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/iconData.js", error: String((e && e.message) || e) }); }

// components/core/Icon.jsx
try { (() => {
// The 77 icons of the Praise Lineup export (assets/icons/), inlined so no network is needed. SF Symbols stand-ins: Lucide + the Tabler metronome.
function Icon({
  name,
  size = 20,
  color = 'currentColor',
  label,
  style
}) {
  const svg = __ds_scope.iconData[name];
  return /*#__PURE__*/React.createElement("svg", {
    role: label ? 'img' : undefined,
    "aria-label": label,
    "aria-hidden": label ? undefined : true,
    width: size,
    height: size,
    viewBox: svg ? svg.vb : '0 0 24 24',
    fill: "none",
    stroke: color,
    strokeWidth: "2",
    strokeLinecap: "round",
    strokeLinejoin: "round",
    style: {
      display: 'inline-block',
      flexShrink: 0,
      color,
      ...style
    },
    dangerouslySetInnerHTML: svg ? {
      __html: svg.body
    } : undefined
  });
}
Object.assign(__ds_scope, { Icon });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/Icon.jsx", error: String((e && e.message) || e) }); }

// components/core/Avatar.jsx
try { (() => {
const HUES = [['var(--green-100)', 'var(--green-800)'], ['var(--dawn-100)', 'var(--dawn-600)'], ['var(--sky-50)', 'var(--sky-500)'], ['var(--linen-100)', 'var(--linen-700)'], ['var(--red-50)', 'var(--red-600)']];
function Avatar({
  name = '',
  size = 32,
  ready,
  ring,
  style
}) {
  const initials = name.split(' ').map(w => w[0]).join('').slice(0, 2).toUpperCase();
  let h = 0;
  for (let i = 0; i < name.length; i++) h = (h + name.charCodeAt(i)) % HUES.length;
  const [bg, fg] = HUES[h];
  return /*#__PURE__*/React.createElement("span", {
    title: name,
    style: {
      position: 'relative',
      display: 'inline-flex',
      width: size,
      height: size,
      flexShrink: 0,
      ...style
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      width: size,
      height: size,
      borderRadius: '50%',
      background: bg,
      color: fg,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      font: '600 ' + Math.round(size * 0.4) + 'px/1 var(--font-sans)',
      boxShadow: ring ? '0 0 0 2px var(--surface-card)' : 'none'
    }
  }, initials), ready && /*#__PURE__*/React.createElement("span", {
    style: {
      position: 'absolute',
      right: -2,
      bottom: -2,
      width: Math.max(14, size * 0.42),
      height: Math.max(14, size * 0.42),
      borderRadius: '50%',
      background: 'var(--ready)',
      color: '#fff',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      boxShadow: '0 0 0 2px var(--surface-card)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "check",
    size: Math.max(9, size * 0.26)
  })));
}
Object.assign(__ds_scope, { Avatar });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/Avatar.jsx", error: String((e && e.message) || e) }); }

// components/core/Badge.jsx
try { (() => {
const TONES = {
  neutral: {
    bg: 'var(--surface-sunken)',
    fg: 'var(--text-secondary)'
  },
  accent: {
    bg: 'var(--accent-soft)',
    fg: 'var(--accent-soft-text)'
  },
  solid: {
    bg: 'var(--accent)',
    fg: 'var(--text-on-accent)'
  },
  starter: {
    bg: 'transparent',
    fg: 'var(--accent)',
    bd: 'var(--accent)'
  },
  warning: {
    bg: 'var(--warning-soft)',
    fg: 'var(--warning-soft-text)'
  },
  danger: {
    bg: 'var(--danger-soft)',
    fg: 'var(--danger-soft-text)'
  }
};
function Badge({
  tone = 'neutral',
  icon,
  children,
  style
}) {
  const t = TONES[tone] || TONES.neutral;
  return /*#__PURE__*/React.createElement("span", {
    style: {
      display: 'inline-flex',
      alignItems: 'center',
      gap: 4,
      height: 22,
      padding: '0 8px',
      borderRadius: 'var(--radius-pill)',
      background: t.bg,
      color: t.fg,
      boxShadow: t.bd ? 'inset 0 0 0 1px ' + t.bd : 'none',
      font: '600 12px/1 var(--font-sans)',
      whiteSpace: 'nowrap',
      ...style
    }
  }, icon && /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: 12
  }), children);
}
Object.assign(__ds_scope, { Badge });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/Badge.jsx", error: String((e && e.message) || e) }); }

// components/core/Button.jsx
try { (() => {
const SIZES = {
  sm: {
    h: 32,
    px: 14,
    f: 15,
    i: 16,
    g: 6
  },
  md: {
    h: 44,
    px: 20,
    f: 17,
    i: 18,
    g: 8
  },
  lg: {
    h: 56,
    px: 26,
    f: 17,
    i: 20,
    g: 10
  }
};
function Button({
  variant = 'filled',
  size = 'md',
  icon,
  iconRight,
  full,
  disabled,
  onClick,
  children,
  style
}) {
  const [pressed, setPressed] = React.useState(false);
  const s = SIZES[size] || SIZES.md;
  const v = {
    filled: {
      bg: pressed ? 'var(--accent-pressed)' : 'var(--accent)',
      fg: 'var(--text-on-accent)',
      sh: 'var(--shadow-accent)'
    },
    tinted: {
      bg: 'var(--accent-soft)',
      fg: 'var(--accent-soft-text)'
    },
    secondary: {
      bg: 'var(--surface-sunken)',
      fg: 'var(--text-primary)'
    },
    plain: {
      bg: 'transparent',
      fg: 'var(--accent)'
    },
    destructive: {
      bg: 'var(--danger-soft)',
      fg: 'var(--danger)'
    }
  }[variant];
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    disabled: disabled,
    onClick: onClick,
    onPointerDown: () => setPressed(true),
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      display: full ? 'flex' : 'inline-flex',
      width: full ? '100%' : undefined,
      alignItems: 'center',
      justifyContent: 'center',
      gap: s.g,
      height: s.h,
      padding: '0 ' + s.px + 'px',
      borderRadius: 'var(--radius-pill)',
      border: 0,
      background: v.bg,
      color: v.fg,
      boxShadow: variant === 'filled' && !disabled ? v.sh : 'none',
      font: '600 ' + s.f + 'px/1 var(--font-sans)',
      letterSpacing: '-.01em',
      cursor: disabled ? 'default' : 'pointer',
      opacity: disabled ? 0.4 : pressed && variant !== 'filled' ? 0.7 : 1,
      transform: pressed && !disabled ? 'scale(var(--press-scale))' : 'none',
      transition: 'transform var(--dur-fast) var(--ease-out), background var(--dur-fast)',
      whiteSpace: 'nowrap',
      ...style
    }
  }, icon && /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: s.i
  }), children, iconRight && /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: iconRight,
    size: s.i
  }));
}
Object.assign(__ds_scope, { Button });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/Button.jsx", error: String((e && e.message) || e) }); }

// components/core/IconButton.jsx
try { (() => {
function IconButton({
  icon,
  variant = 'plain',
  size = 44,
  label,
  active,
  onClick,
  disabled,
  style
}) {
  const [pressed, setPressed] = React.useState(false);
  const v = active ? {
    bg: 'var(--accent)',
    fg: 'var(--text-on-accent)',
    bd: 'transparent'
  } : {
    plain: {
      bg: 'transparent',
      fg: 'var(--accent)',
      bd: 'transparent'
    },
    tinted: {
      bg: 'var(--accent-soft)',
      fg: 'var(--accent-soft-text)',
      bd: 'transparent'
    },
    filled: {
      bg: 'var(--accent)',
      fg: 'var(--text-on-accent)',
      bd: 'transparent'
    },
    secondary: {
      bg: 'var(--surface-sunken)',
      fg: 'var(--text-primary)',
      bd: 'transparent'
    },
    glass: {
      bg: 'var(--surface-glass)',
      fg: 'var(--text-primary)',
      bd: 'var(--border-subtle)'
    }
  }[variant];
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": label,
    title: label,
    onClick: onClick,
    disabled: disabled,
    onPointerDown: () => setPressed(true),
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      width: size,
      height: size,
      flexShrink: 0,
      borderRadius: '50%',
      display: 'inline-flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: v.bg,
      color: v.fg,
      border: '0.5px solid ' + v.bd,
      backdropFilter: variant === 'glass' ? 'var(--blur-glass)' : undefined,
      WebkitBackdropFilter: variant === 'glass' ? 'var(--blur-glass)' : undefined,
      boxShadow: variant === 'glass' ? 'var(--shadow-xs)' : 'none',
      cursor: 'pointer',
      padding: 0,
      opacity: disabled ? 0.35 : pressed ? 0.7 : 1,
      transform: pressed ? 'scale(.94)' : 'none',
      transition: 'transform var(--dur-fast) var(--ease-out), background var(--dur-fast)',
      ...style
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: Math.round(size * 0.45)
  }));
}
Object.assign(__ds_scope, { IconButton });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/core/IconButton.jsx", error: String((e && e.message) || e) }); }

// components/feed/PostCard.jsx
try { (() => {
const KIND = {
  announcement: {
    label: 'Announcement',
    icon: 'megaphone',
    fg: 'var(--warning-soft-text)'
  },
  devotion: {
    label: 'Devotion',
    icon: 'book-open',
    fg: 'var(--accent)'
  },
  prayer: {
    label: 'Prayer request',
    icon: 'hand-heart',
    fg: 'var(--sky-500)'
  },
  note: {
    label: 'Note',
    icon: 'sticky-note',
    fg: 'var(--text-secondary)'
  }
};
function PostCard({
  type = 'devotion',
  author,
  role,
  time,
  title,
  body,
  verse,
  praying = 0,
  prayed,
  onPray,
  expires,
  pinned,
  onMenu
}) {
  const k = KIND[type];
  return /*#__PURE__*/React.createElement("article", {
    style: {
      background: 'var(--surface-card)',
      borderRadius: 'var(--radius-card)',
      boxShadow: pinned ? 'inset 0 0 0 1.5px var(--dawn-300), var(--shadow-card)' : 'var(--shadow-card)',
      padding: 16,
      display: 'flex',
      flexDirection: 'column',
      gap: 12
    }
  }, /*#__PURE__*/React.createElement("header", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 10
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Avatar, {
    name: author,
    size: 36
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      minWidth: 0
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      font: 'var(--type-headline)',
      color: 'var(--text-primary)'
    }
  }, author), /*#__PURE__*/React.createElement("div", {
    style: {
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)'
    }
  }, [role, time].filter(Boolean).join(' · '))), onMenu !== null && /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": "More",
    onClick: onMenu,
    style: {
      border: 0,
      background: 'none',
      color: 'var(--text-tertiary)',
      cursor: 'pointer',
      padding: 4,
      display: 'flex'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "ellipsis",
    size: 20
  }))), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 6,
      font: 'var(--type-overline)',
      letterSpacing: 'var(--tracking-overline)',
      textTransform: 'uppercase',
      color: k.fg
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: pinned ? 'pin' : k.icon,
    size: 14
  }), pinned ? 'Pinned · ' + k.label : k.label), title && /*#__PURE__*/React.createElement("div", {
    style: {
      font: 'var(--type-display-s)',
      color: 'var(--text-primary)'
    }
  }, title), verse && /*#__PURE__*/React.createElement("blockquote", {
    style: {
      margin: 0,
      font: 'italic 400 18px/1.4 var(--font-serif)',
      color: 'var(--text-primary)'
    }
  }, verse), body && /*#__PURE__*/React.createElement("p", {
    style: {
      margin: 0,
      font: 'var(--type-body)',
      color: 'var(--text-primary)',
      textWrap: 'pretty'
    }
  }, body), (type === 'prayer' || onPray) && /*#__PURE__*/React.createElement("footer", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 10
    }
  }, /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-pressed": !!prayed,
    onClick: onPray,
    style: {
      height: 34,
      padding: '0 14px',
      border: 0,
      borderRadius: 999,
      cursor: 'pointer',
      display: 'flex',
      alignItems: 'center',
      gap: 6,
      background: prayed ? 'var(--accent-soft)' : 'var(--surface-sunken)',
      color: prayed ? 'var(--accent-soft-text)' : 'var(--text-primary)',
      font: '600 14px/1 var(--font-sans)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "hand-heart",
    size: 16
  }), prayed ? 'Praying' : 'Pray', praying ? ' · ' + praying : ''), expires && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-footnote)',
      color: 'var(--text-tertiary)',
      marginLeft: 'auto'
    }
  }, expires)));
}
Object.assign(__ds_scope, { PostCard });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/feed/PostCard.jsx", error: String((e && e.message) || e) }); }

// components/feedback/Banner.jsx
try { (() => {
const T = {
  announcement: {
    bg: 'var(--warning-soft)',
    fg: 'var(--warning-soft-text)',
    icon: 'megaphone'
  },
  info: {
    bg: 'var(--accent-soft)',
    fg: 'var(--accent-soft-text)',
    icon: 'info'
  },
  offline: {
    bg: 'var(--surface-sunken)',
    fg: 'var(--text-secondary)',
    icon: 'cloud-off'
  },
  scheduled: {
    bg: 'var(--accent-soft)',
    fg: 'var(--accent-soft-text)',
    icon: 'calendar-check'
  },
  unscheduled: {
    bg: 'var(--surface-sunken)',
    fg: 'var(--text-secondary)',
    icon: 'calendar-x'
  },
  danger: {
    bg: 'var(--danger-soft)',
    fg: 'var(--danger-soft-text)',
    icon: 'circle-alert'
  }
};
function Banner({
  tone = 'announcement',
  icon,
  title,
  children,
  onClose,
  action
}) {
  const t = T[tone] || T.info;
  return /*#__PURE__*/React.createElement("div", {
    role: "status",
    style: {
      display: 'flex',
      gap: 12,
      alignItems: 'flex-start',
      padding: '12px 14px',
      borderRadius: 16,
      background: t.bg
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      color: t.fg,
      paddingTop: 1
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon || t.icon,
    size: 20
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      minWidth: 0,
      display: 'flex',
      flexDirection: 'column',
      gap: 2
    }
  }, title && /*#__PURE__*/React.createElement("span", {
    style: {
      font: '600 15px/20px var(--font-sans)',
      color: tone === 'offline' || tone === 'unscheduled' ? 'var(--text-primary)' : t.fg
    }
  }, title), children && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-subhead)',
      color: 'var(--text-primary)'
    }
  }, children), action), onClose && /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": "Dismiss",
    onClick: onClose,
    style: {
      border: 0,
      background: 'none',
      padding: 0,
      cursor: 'pointer',
      color: t.fg,
      display: 'flex'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "x",
    size: 18
  })));
}
Object.assign(__ds_scope, { Banner });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/feedback/Banner.jsx", error: String((e && e.message) || e) }); }

// components/feedback/ProgressRing.jsx
try { (() => {
function ProgressRing({
  value = 0,
  total = 1,
  size = 44,
  stroke = 4,
  label,
  children
}) {
  const r = (size - stroke) / 2,
    c = 2 * Math.PI * r,
    p = total ? Math.min(1, value / total) : 0;
  return /*#__PURE__*/React.createElement("span", {
    style: {
      position: 'relative',
      display: 'inline-flex',
      width: size,
      height: size,
      flexShrink: 0
    }
  }, /*#__PURE__*/React.createElement("svg", {
    width: size,
    height: size,
    style: {
      transform: 'rotate(-90deg)'
    },
    "aria-label": label || value + ' of ' + total
  }, /*#__PURE__*/React.createElement("circle", {
    cx: size / 2,
    cy: size / 2,
    r: r,
    fill: "none",
    stroke: "var(--border-strong)",
    strokeWidth: stroke
  }), /*#__PURE__*/React.createElement("circle", {
    cx: size / 2,
    cy: size / 2,
    r: r,
    fill: "none",
    stroke: "var(--ready)",
    strokeWidth: stroke,
    strokeLinecap: "round",
    strokeDasharray: c,
    strokeDashoffset: c * (1 - p),
    style: {
      transition: 'stroke-dashoffset var(--dur-slow) var(--ease-out)'
    }
  })), /*#__PURE__*/React.createElement("span", {
    style: {
      position: 'absolute',
      inset: 0,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      font: '700 ' + Math.round(size * 0.27) + 'px/1 var(--font-sans)',
      fontVariantNumeric: 'tabular-nums',
      color: 'var(--text-primary)'
    }
  }, children != null ? children : value + '/' + total));
}
Object.assign(__ds_scope, { ProgressRing });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/feedback/ProgressRing.jsx", error: String((e && e.message) || e) }); }

// components/forms/SearchField.jsx
try { (() => {
function SearchField({
  value,
  onChange,
  placeholder = 'Search'
}) {
  return /*#__PURE__*/React.createElement("label", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 6,
      height: 36,
      padding: '0 10px',
      borderRadius: 10,
      background: 'var(--surface-sunken)',
      color: 'var(--text-tertiary)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "search",
    size: 17
  }), /*#__PURE__*/React.createElement("input", {
    value: value,
    placeholder: placeholder,
    onChange: e => onChange && onChange(e.target.value),
    style: {
      flex: 1,
      minWidth: 0,
      border: 0,
      outline: 'none',
      background: 'transparent',
      font: 'var(--type-body)',
      color: 'var(--text-primary)'
    }
  }), value ? /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": "Clear",
    onClick: () => onChange && onChange(''),
    style: {
      border: 0,
      background: 'none',
      padding: 0,
      cursor: 'pointer',
      color: 'var(--text-tertiary)',
      display: 'flex'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "circle-x",
    size: 17
  })) : null);
}
Object.assign(__ds_scope, { SearchField });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/forms/SearchField.jsx", error: String((e && e.message) || e) }); }

// components/forms/SegmentedControl.jsx
try { (() => {
function SegmentedControl({
  options,
  value,
  onChange,
  size = 'md',
  full = true
}) {
  const h = size === 'sm' ? 28 : 34;
  return /*#__PURE__*/React.createElement("div", {
    role: "tablist",
    style: {
      display: full ? 'flex' : 'inline-flex',
      padding: 2,
      gap: 2,
      borderRadius: 10,
      background: 'var(--surface-sunken)',
      width: full ? '100%' : undefined
    }
  }, options.map(o => {
    const opt = typeof o === 'string' ? {
      value: o,
      label: o
    } : o;
    const on = opt.value === value;
    return /*#__PURE__*/React.createElement("button", {
      key: opt.value,
      type: "button",
      role: "tab",
      "aria-selected": on,
      onClick: () => onChange && onChange(opt.value),
      style: {
        flex: full ? 1 : undefined,
        height: h,
        padding: '0 12px',
        border: 0,
        borderRadius: 8,
        cursor: 'pointer',
        background: on ? 'var(--surface-raised)' : 'transparent',
        boxShadow: on ? '0 1px 3px rgba(0,0,0,.12)' : 'none',
        color: 'var(--text-primary)',
        font: (on ? 600 : 500) + ' ' + (size === 'sm' ? 13 : 14) + 'px/1 var(--font-sans)',
        transition: 'background var(--dur-fast)'
      }
    }, opt.label);
  }));
}
Object.assign(__ds_scope, { SegmentedControl });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/forms/SegmentedControl.jsx", error: String((e && e.message) || e) }); }

// components/forms/Stepper.jsx
try { (() => {
function Btn({
  icon,
  onClick,
  disabled,
  label,
  size
}) {
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": label,
    onClick: onClick,
    disabled: disabled,
    style: {
      width: size,
      height: size,
      borderRadius: '50%',
      border: 0,
      background: 'var(--surface-sunken)',
      color: 'var(--text-primary)',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      cursor: 'pointer',
      opacity: disabled ? 0.35 : 1,
      padding: 0
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: size * 0.45
  }));
}
function Stepper({
  value,
  unit,
  caption,
  onDecrement,
  onIncrement,
  min,
  max,
  size = 36
}) {
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'inline-flex',
      alignItems: 'center',
      gap: 10
    }
  }, /*#__PURE__*/React.createElement(Btn, {
    icon: "minus",
    label: "Decrease",
    size: size,
    onClick: onDecrement,
    disabled: min != null && value <= min
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      minWidth: 56,
      textAlign: 'center',
      display: 'flex',
      flexDirection: 'column',
      gap: 2
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '600 22px/1 var(--font-sans)',
      fontVariantNumeric: 'tabular-nums',
      color: 'var(--text-primary)'
    }
  }, value, unit && /*#__PURE__*/React.createElement("span", {
    style: {
      font: '500 12px/1 var(--font-sans)',
      color: 'var(--text-secondary)',
      marginLeft: 3
    }
  }, unit)), caption && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-caption2)',
      color: 'var(--text-tertiary)'
    }
  }, caption)), /*#__PURE__*/React.createElement(Btn, {
    icon: "plus",
    label: "Increase",
    size: size,
    onClick: onIncrement,
    disabled: max != null && value >= max
  }));
}
Object.assign(__ds_scope, { Stepper });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/forms/Stepper.jsx", error: String((e && e.message) || e) }); }

// components/forms/Switch.jsx
try { (() => {
function Switch({
  checked,
  onChange,
  disabled,
  label
}) {
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    role: "switch",
    "aria-checked": !!checked,
    "aria-label": label,
    disabled: disabled,
    onClick: () => onChange && onChange(!checked),
    style: {
      width: 51,
      height: 31,
      borderRadius: 999,
      border: 0,
      padding: 2,
      flexShrink: 0,
      cursor: 'pointer',
      opacity: disabled ? 0.4 : 1,
      background: checked ? 'var(--accent)' : 'var(--border-strong)',
      transition: 'background var(--dur-base) var(--ease-out)',
      display: 'flex'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      width: 27,
      height: 27,
      borderRadius: '50%',
      background: '#fff',
      boxShadow: '0 2px 6px rgba(0,0,0,.18)',
      transform: checked ? 'translateX(20px)' : 'none',
      transition: 'transform var(--dur-base) var(--ease-spring)'
    }
  }));
}
Object.assign(__ds_scope, { Switch });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/forms/Switch.jsx", error: String((e && e.message) || e) }); }

// components/forms/TextField.jsx
try { (() => {
function TextField({
  label,
  value,
  placeholder,
  onChange,
  helper,
  error,
  mono,
  multiline,
  rows = 4,
  style
}) {
  const [focus, setFocus] = React.useState(false);
  const Tag = multiline ? 'textarea' : 'input';
  return /*#__PURE__*/React.createElement("label", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 6,
      ...style
    }
  }, label && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-footnote)',
      fontWeight: 500,
      color: 'var(--text-secondary)'
    }
  }, label), /*#__PURE__*/React.createElement(Tag, {
    value: value,
    placeholder: placeholder,
    rows: multiline ? rows : undefined,
    onChange: e => onChange && onChange(e.target.value),
    onFocus: () => setFocus(true),
    onBlur: () => setFocus(false),
    style: {
      minHeight: 44,
      padding: multiline ? '12px 14px' : '0 14px',
      borderRadius: 12,
      border: 0,
      outline: 'none',
      resize: 'vertical',
      background: 'var(--surface-card)',
      color: 'var(--text-primary)',
      font: mono ? 'var(--type-mono)' : 'var(--type-body)',
      boxShadow: error ? 'inset 0 0 0 1.5px var(--danger)' : focus ? 'inset 0 0 0 1.5px var(--accent), 0 0 0 4px var(--focus-ring)' : 'inset 0 0 0 1px var(--border-subtle)',
      transition: 'box-shadow var(--dur-fast)'
    }
  }), (error || helper) && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-caption)',
      color: error ? 'var(--danger)' : 'var(--text-tertiary)'
    }
  }, error || helper));
}
Object.assign(__ds_scope, { TextField });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/forms/TextField.jsx", error: String((e && e.message) || e) }); }

// components/groups/ChoiceCard.jsx
try { (() => {
function ChoiceCard({
  icon,
  title,
  subtitle,
  selected,
  onClick,
  accessory = 'chevron'
}) {
  const [pressed, setPressed] = React.useState(false);
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onClick,
    "aria-pressed": selected,
    onPointerDown: () => setPressed(true),
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      width: '100%',
      display: 'flex',
      alignItems: 'center',
      gap: 14,
      padding: 16,
      border: 0,
      borderRadius: 20,
      cursor: 'pointer',
      textAlign: 'left',
      color: 'var(--text-primary)',
      background: selected ? 'var(--accent-soft)' : 'var(--surface-card)',
      boxShadow: selected ? 'inset 0 0 0 2px var(--accent)' : 'var(--shadow-card)',
      transform: pressed ? 'scale(.985)' : 'none',
      transition: 'transform 120ms var(--ease-out)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      flex: '0 0 48px',
      height: 48,
      borderRadius: 14,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: selected ? 'var(--accent)' : 'var(--accent-soft)',
      color: selected ? 'var(--text-on-accent)' : 'var(--accent)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: 24
  })), /*#__PURE__*/React.createElement("span", {
    style: {
      flex: 1,
      minWidth: 0,
      display: 'flex',
      flexDirection: 'column',
      gap: 3
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 19px/1.2 var(--font-sans)',
      letterSpacing: '-.01em'
    }
  }, title), subtitle && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-subhead)',
      color: 'var(--text-secondary)',
      textWrap: 'pretty'
    }
  }, subtitle)), accessory === 'chevron' ? /*#__PURE__*/React.createElement("span", {
    style: {
      color: 'var(--text-tertiary)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "chevron-right",
    size: 20
  })) : accessory === 'radio' ? /*#__PURE__*/React.createElement("span", {
    style: {
      color: selected ? 'var(--accent)' : 'var(--border-strong)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: selected ? 'circle-check' : 'circle',
    size: 24
  })) : accessory);
}
Object.assign(__ds_scope, { ChoiceCard });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/ChoiceCard.jsx", error: String((e && e.message) || e) }); }

// components/groups/FreeSongsMeter.jsx
try { (() => {
function FreeSongsMeter({
  used = 0,
  total = 30,
  plus,
  onPlus
}) {
  const full = used >= total,
    p = Math.min(1, used / total);
  if (plus) return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 8,
      font: 'var(--type-subhead)',
      color: 'var(--text-secondary)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 11px/1 var(--font-sans)',
      letterSpacing: '.06em',
      padding: '4px 8px',
      borderRadius: 999,
      background: 'var(--accent)',
      color: 'var(--text-on-accent)'
    }
  }, "PLUS"), "Unlimited songs of your own");
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 8
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'baseline',
      gap: 8
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      flex: 1,
      font: 'var(--type-headline)',
      color: 'var(--text-primary)'
    }
  }, used, " of ", total, " free songs"), onPlus && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onPlus,
    style: {
      border: 0,
      background: 'none',
      padding: 0,
      cursor: 'pointer',
      color: 'var(--accent)',
      font: '600 15px/1 var(--font-sans)'
    }
  }, "More with Plus")), /*#__PURE__*/React.createElement("div", {
    role: "progressbar",
    "aria-valuemin": 0,
    "aria-valuemax": total,
    "aria-valuenow": used,
    style: {
      height: 6,
      borderRadius: 3,
      background: 'var(--surface-sunken)',
      overflow: 'hidden'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      width: p * 100 + '%',
      height: '100%',
      borderRadius: 3,
      background: full ? 'var(--warning)' : 'var(--accent-bright)'
    }
  })), full && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-footnote)',
      color: 'var(--warning-soft-text)'
    }
  }, "All 30 used. Group songs never count."));
}
Object.assign(__ds_scope, { FreeSongsMeter });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/FreeSongsMeter.jsx", error: String((e && e.message) || e) }); }

// components/groups/GroupChips.jsx
try { (() => {
function GroupChips({
  options = [],
  value,
  onChange,
  label
}) {
  return /*#__PURE__*/React.createElement("div", {
    role: "radiogroup",
    "aria-label": label,
    style: {
      display: 'flex',
      gap: 6,
      overflowX: 'auto',
      scrollbarWidth: 'none',
      padding: '1px 1px 2px'
    }
  }, options.map(o => {
    const v = typeof o === 'string' ? o : o.value,
      l = typeof o === 'string' ? o : o.label,
      ic = typeof o === 'string' ? null : o.icon,
      on = v === value;
    return /*#__PURE__*/React.createElement("button", {
      key: v,
      type: "button",
      role: "radio",
      "aria-checked": on,
      onClick: () => onChange && onChange(v),
      style: {
        flex: '0 0 auto',
        height: 32,
        padding: '0 14px',
        borderRadius: 999,
        border: 0,
        cursor: 'pointer',
        font: (on ? '600' : '500') + ' 14px/1 var(--font-sans)',
        background: on ? 'var(--accent)' : 'var(--surface-card)',
        color: on ? 'var(--text-on-accent)' : 'var(--text-primary)',
        boxShadow: on ? 'none' : 'inset 0 0 0 1px var(--border-strong)'
      }
    }, ic && /*#__PURE__*/React.createElement(__ds_scope.Icon, {
      name: ic,
      size: 12,
      style: {
        marginRight: 6,
        verticalAlign: '-1px'
      }
    }), l);
  }));
}
Object.assign(__ds_scope, { GroupChips });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/GroupChips.jsx", error: String((e && e.message) || e) }); }

// components/groups/GroupTag.jsx
try { (() => {
const K = {
  church: ['var(--group-church)', 'var(--group-church-line)'],
  band: ['var(--group-band)', 'var(--group-band-line)'],
  mine: ['var(--group-mine)', 'var(--group-mine-line)'],
  starter: ['var(--group-mine)', 'var(--group-mine-line)']
};
function GroupTag({
  kind = 'mine',
  children,
  style
}) {
  const [fg, line] = K[kind] || K.mine;
  return /*#__PURE__*/React.createElement("span", {
    style: {
      display: 'inline-flex',
      alignItems: 'center',
      height: 18,
      padding: '0 7px',
      borderRadius: 999,
      boxShadow: 'inset 0 0 0 1px ' + line,
      color: fg,
      font: '700 10px/1 var(--font-sans)',
      letterSpacing: '.05em',
      textTransform: 'uppercase',
      whiteSpace: 'nowrap',
      ...style
    }
  }, children || {
    church: 'Church',
    band: 'Band',
    mine: 'Mine',
    starter: 'Songbook'
  }[kind]);
}
Object.assign(__ds_scope, { GroupTag });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/GroupTag.jsx", error: String((e && e.message) || e) }); }

// components/groups/DateRow.jsx
try { (() => {
function DateRow({
  weekday,
  day,
  title,
  subtitle,
  kind,
  group = 'church',
  groupName,
  onClick,
  last,
  highlight
}) {
  const [pressed, setPressed] = React.useState(false);
  return /*#__PURE__*/React.createElement("div", {
    role: onClick ? 'button' : undefined,
    onClick: onClick,
    onPointerDown: () => setPressed(true),
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 12,
      minHeight: 60,
      padding: '8px 14px 8px 12px',
      cursor: onClick ? 'pointer' : 'default',
      background: pressed && onClick ? 'var(--surface-sunken)' : 'transparent',
      boxShadow: last ? 'none' : 'inset 0 -0.5px 0 var(--separator)'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      flex: '0 0 42px',
      height: 46,
      borderRadius: 12,
      display: 'flex',
      flexDirection: 'column',
      alignItems: 'center',
      justifyContent: 'center',
      background: highlight ? 'var(--accent)' : 'var(--surface-sunken)',
      color: highlight ? 'var(--text-on-accent)' : 'var(--text-primary)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 10px/1 var(--font-sans)',
      letterSpacing: '.06em',
      textTransform: 'uppercase',
      opacity: highlight ? .9 : .65
    }
  }, weekday), /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 20px/1.05 var(--font-sans)'
    }
  }, day)), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      minWidth: 0,
      display: 'flex',
      flexDirection: 'column',
      gap: 3
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 6,
      minWidth: 0
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-headline)',
      whiteSpace: 'nowrap',
      overflow: 'hidden',
      textOverflow: 'ellipsis'
    }
  }, title), kind && /*#__PURE__*/React.createElement("span", {
    style: {
      flex: '0 0 auto',
      font: '600 11px/1 var(--font-sans)',
      color: 'var(--text-secondary)',
      padding: '3px 6px',
      borderRadius: 6,
      background: 'var(--surface-sunken)'
    }
  }, kind)), subtitle && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)',
      whiteSpace: 'nowrap',
      overflow: 'hidden',
      textOverflow: 'ellipsis'
    }
  }, subtitle)), group && /*#__PURE__*/React.createElement(__ds_scope.GroupTag, {
    kind: group
  }, groupName), onClick && /*#__PURE__*/React.createElement("span", {
    style: {
      color: 'var(--text-tertiary)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "chevron-right",
    size: 18
  })));
}
Object.assign(__ds_scope, { DateRow });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/DateRow.jsx", error: String((e && e.message) || e) }); }

// components/groups/SetHeader.jsx
try { (() => {
function SetHeader({
  set,
  count,
  duration,
  song,
  of,
  stage,
  style
}) {
  if (stage) return /*#__PURE__*/React.createElement("span", {
    style: {
      display: 'inline-flex',
      alignItems: 'center',
      gap: 8,
      font: '700 12px/1 var(--font-sans)',
      letterSpacing: '.08em',
      textTransform: 'uppercase',
      color: 'var(--accent)',
      ...style
    }
  }, set != null && /*#__PURE__*/React.createElement("span", {
    style: {
      padding: '4px 8px',
      borderRadius: 999,
      background: 'var(--accent-soft)',
      color: 'var(--accent-soft-text)'
    }
  }, "Set ", set), /*#__PURE__*/React.createElement("span", null, "Song ", song, " of ", of));
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'baseline',
      gap: 8,
      padding: '0 4px',
      ...style
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 17px/22px var(--font-sans)',
      color: 'var(--text-primary)'
    }
  }, set != null ? 'Set ' + set : 'Setlist'), /*#__PURE__*/React.createElement("span", {
    style: {
      font: '600 13px/18px var(--font-sans)',
      color: 'var(--text-secondary)'
    }
  }, count, " songs", duration ? ' · ' + duration : ''));
}
Object.assign(__ds_scope, { SetHeader });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/SetHeader.jsx", error: String((e && e.message) || e) }); }

// components/lists/ListGroup.jsx
try { (() => {
function ListGroup({
  header,
  footer,
  children,
  inset = true
}) {
  const items = React.Children.toArray(children).filter(Boolean);
  return /*#__PURE__*/React.createElement("section", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 6,
      margin: inset ? '0 var(--screen-margin)' : 0
    }
  }, header && /*#__PURE__*/React.createElement("div", {
    style: {
      padding: '0 16px',
      font: '600 13px/18px var(--font-sans)',
      color: 'var(--text-secondary)'
    }
  }, header), /*#__PURE__*/React.createElement("div", {
    style: {
      background: 'var(--surface-card)',
      borderRadius: 'var(--radius-lg)',
      overflow: 'hidden',
      boxShadow: 'var(--shadow-xs)'
    }
  }, items.map((c, i) => React.isValidElement(c) ? React.cloneElement(c, {
    last: i === items.length - 1
  }) : c)), footer && /*#__PURE__*/React.createElement("div", {
    style: {
      padding: '0 16px',
      font: 'var(--type-footnote)',
      color: 'var(--text-tertiary)'
    }
  }, footer));
}
Object.assign(__ds_scope, { ListGroup });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/lists/ListGroup.jsx", error: String((e && e.message) || e) }); }

// components/lists/ListRow.jsx
try { (() => {
function ListRow({
  icon,
  iconBg = 'var(--accent)',
  title,
  subtitle,
  detail,
  accessory,
  onClick,
  destructive,
  last,
  children
}) {
  const [pressed, setPressed] = React.useState(false);
  let acc = accessory;
  if (accessory === 'chevron') acc = /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "chevron-right",
    size: 18,
    color: "var(--text-tertiary)"
  });
  if (accessory === 'check') acc = /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "check",
    size: 20,
    color: "var(--accent)"
  });
  return /*#__PURE__*/React.createElement("div", {
    onClick: onClick,
    onPointerDown: onClick ? () => setPressed(true) : undefined,
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      position: 'relative',
      display: 'flex',
      alignItems: 'center',
      gap: 12,
      minHeight: 'var(--row-height)',
      padding: '8px 16px',
      cursor: onClick ? 'pointer' : undefined,
      background: pressed ? 'var(--surface-sunken)' : 'transparent',
      transition: 'background var(--dur-fast)'
    }
  }, icon && /*#__PURE__*/React.createElement("span", {
    style: {
      width: 30,
      height: 30,
      borderRadius: 8,
      background: iconBg,
      color: '#fff',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      flexShrink: 0
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: 17
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      minWidth: 0,
      display: 'flex',
      flexDirection: 'column',
      gap: 2
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-body)',
      color: destructive ? 'var(--danger)' : 'var(--text-primary)'
    }
  }, title), subtitle && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-subhead)',
      color: 'var(--text-secondary)'
    }
  }, subtitle), children), detail && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-body)',
      color: 'var(--text-secondary)',
      whiteSpace: 'nowrap'
    }
  }, detail), acc, !last && /*#__PURE__*/React.createElement("span", {
    style: {
      position: 'absolute',
      right: 0,
      bottom: 0,
      left: icon ? 58 : 16,
      height: 0.5,
      background: 'var(--separator)'
    }
  }));
}
Object.assign(__ds_scope, { ListRow });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/lists/ListRow.jsx", error: String((e && e.message) || e) }); }

// components/lists/SongRow.jsx
try { (() => {
function SongRow({
  index,
  title,
  artist,
  keyName,
  tempo,
  time,
  starter,
  ready,
  notTeamKey,
  onClick,
  last,
  trailing
}) {
  const [pressed, setPressed] = React.useState(false);
  return /*#__PURE__*/React.createElement("div", {
    onClick: onClick,
    onPointerDown: onClick ? () => setPressed(true) : undefined,
    onPointerUp: () => setPressed(false),
    onPointerLeave: () => setPressed(false),
    style: {
      position: 'relative',
      display: 'flex',
      alignItems: 'center',
      gap: 12,
      padding: '12px 16px',
      minHeight: 64,
      cursor: onClick ? 'pointer' : undefined,
      background: pressed ? 'var(--surface-sunken)' : 'transparent',
      transition: 'background var(--dur-fast)'
    }
  }, index != null && /*#__PURE__*/React.createElement("span", {
    style: {
      width: 20,
      font: '500 15px/1 var(--font-mono)',
      color: 'var(--text-tertiary)',
      textAlign: 'center'
    }
  }, index), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      minWidth: 0,
      display: 'flex',
      flexDirection: 'column',
      gap: 3
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 6,
      font: 'var(--type-headline)',
      color: 'var(--text-primary)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      overflow: 'hidden',
      textOverflow: 'ellipsis',
      whiteSpace: 'nowrap'
    }
  }, title), starter && /*#__PURE__*/React.createElement(__ds_scope.Badge, {
    tone: "starter",
    icon: "file-music",
    style: {
      height: 18,
      fontSize: 11
    }
  }, "Songbook")), /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-subhead)',
      color: 'var(--text-secondary)',
      overflow: 'hidden',
      textOverflow: 'ellipsis',
      whiteSpace: 'nowrap'
    }
  }, [artist, time, tempo && tempo + ' BPM'].filter(Boolean).join(' · '))), keyName && /*#__PURE__*/React.createElement("span", {
    style: {
      minWidth: 34,
      height: 28,
      padding: '0 8px',
      borderRadius: 8,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: notTeamKey ? 'var(--warning-soft)' : 'var(--accent-soft)',
      color: notTeamKey ? 'var(--warning-soft-text)' : 'var(--accent-soft-text)',
      font: '700 15px/1 var(--font-sans)'
    }
  }, keyName), ready != null && /*#__PURE__*/React.createElement("span", {
    "aria-label": ready ? 'Ready' : 'Not ready',
    style: {
      width: 22,
      height: 22,
      borderRadius: '50%',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: ready ? 'var(--ready)' : 'transparent',
      boxShadow: ready ? 'none' : 'inset 0 0 0 1.5px var(--linen-300)',
      color: '#fff'
    }
  }, ready && /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "check",
    size: 13
  })), trailing, !last && /*#__PURE__*/React.createElement("span", {
    style: {
      position: 'absolute',
      right: 0,
      bottom: 0,
      left: index != null ? 48 : 16,
      height: 0.5,
      background: 'var(--separator)'
    }
  }));
}
Object.assign(__ds_scope, { SongRow });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/lists/SongRow.jsx", error: String((e && e.message) || e) }); }

// components/music/BeatLights.jsx
try { (() => {
function BeatLights({
  beats = 4,
  current = -1,
  size = 10
}) {
  return /*#__PURE__*/React.createElement("div", {
    "aria-hidden": "true",
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: size * 0.6
    }
  }, Array.from({
    length: beats
  }, (_, i) => {
    const on = i === current,
      first = i === 0;
    return /*#__PURE__*/React.createElement("span", {
      key: i,
      style: {
        width: first ? size * 2 : size,
        height: size,
        borderRadius: size,
        background: on ? first ? 'var(--dawn-400)' : 'var(--accent)' : 'var(--border-strong)',
        boxShadow: on ? '0 0 0 3px ' + (first ? 'rgba(227,174,63,.25)' : 'var(--focus-ring)') : 'none',
        transition: on ? 'none' : 'background 160ms ease-out, box-shadow 160ms'
      }
    });
  }));
}
Object.assign(__ds_scope, { BeatLights });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/BeatLights.jsx", error: String((e && e.message) || e) }); }

// components/music/ChordChart.jsx
try { (() => {
const SHARP = ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
const FLAT = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B'];
const IDX = {
  C: 0,
  D: 2,
  E: 4,
  F: 5,
  G: 7,
  A: 9,
  B: 11
};
function shiftNote(n, by, flats) {
  const m = n.match(/^([A-G])([#b♯♭]?)$/);
  if (!m) return n;
  let i = IDX[m[1]] + (m[2] === '#' || m[2] === '♯' ? 1 : m[2] === 'b' || m[2] === '♭' ? -1 : 0);
  i = ((i + by) % 12 + 12) % 12;
  return (flats ? FLAT : SHARP)[i];
}
function shiftChord(c, by, flats) {
  const m = c.match(/^([A-G][#b]?)([^/]*)(?:\/([A-G][#b]?))?$/);
  if (!m) return c;
  return shiftNote(m[1], by, flats) + m[2] + (m[3] ? '/' + shiftNote(m[3], by, flats) : '');
}
function parse(line) {
  const segs = [];
  const re = /\[([^\]]+)\]/g;
  let last = 0,
    chord = null,
    m;
  while (m = re.exec(line)) {
    segs.push({
      chord,
      text: line.slice(last, m.index)
    });
    chord = m[1];
    last = re.lastIndex;
  }
  segs.push({
    chord,
    text: line.slice(last)
  });
  return segs.filter((s, i) => i > 0 || s.text);
}
function ChordChart({
  sections = [],
  transpose = 0,
  capo = 0,
  flats,
  lyricsOnly,
  showNotes = true,
  size = 18,
  columns = 1,
  onChordTap,
  onLineTap,
  credits,
  style
}) {
  const by = transpose - capo;
  const useFlats = flats != null ? flats : false;
  return /*#__PURE__*/React.createElement("div", {
    style: {
      columnCount: columns,
      columnGap: size * 2.2,
      columnRule: columns > 1 ? '0.5px solid var(--separator)' : undefined,
      fontSize: size,
      ...style
    }
  }, sections.map((s, si) => /*#__PURE__*/React.createElement("section", {
    key: si,
    style: {
      breakInside: 'avoid',
      marginBottom: '1.1em'
    }
  }, s.label && /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 8,
      marginBottom: '0.35em'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 0.62em/1.2 var(--font-sans)',
      letterSpacing: '.08em',
      textTransform: 'uppercase',
      color: 'var(--section-label)'
    }
  }, s.label), showNotes && s.note && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'italic 500 0.72em/1.2 var(--font-sans)',
      color: 'var(--note)',
      background: 'var(--note-bg)',
      padding: '2px 8px',
      borderRadius: 6
    }
  }, s.note)), s.repeat ? /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 6,
      font: '600 0.85em/1.4 var(--font-sans)',
      color: 'var(--text-secondary)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "repeat-2",
    size: size * 0.8
  }), s.repeat, " again") : s.lines.map((ln, li) => {
    const text = typeof ln === 'string' ? ln : ln.text;
    const note = typeof ln === 'string' ? null : ln.note;
    const segs = parse(text);
    const hasChords = !lyricsOnly && segs.some(x => x.chord);
    return /*#__PURE__*/React.createElement("div", {
      key: li,
      onClick: onLineTap ? () => onLineTap(si, li) : undefined,
      style: {
        display: 'flex',
        alignItems: 'flex-end',
        flexWrap: 'wrap',
        columnGap: '0.6em',
        marginBottom: hasChords ? '0.25em' : '0.1em',
        cursor: onLineTap ? 'text' : undefined
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexWrap: 'wrap',
        alignItems: 'flex-end'
      }
    }, segs.map((g, gi) => {
      const name = g.chord ? shiftChord(g.chord, by, useFlats) : null;
      return /*#__PURE__*/React.createElement("span", {
        key: gi,
        style: {
          display: 'inline-flex',
          flexDirection: 'column',
          whiteSpace: 'pre'
        }
      }, hasChords && /*#__PURE__*/React.createElement("span", {
        onClick: name && onChordTap ? e => {
          e.stopPropagation();
          onChordTap(name);
        } : undefined,
        style: {
          font: 'var(--chord-weight) ' + 'calc(1em * var(--chord-scale))/1.25 var(--font-chord)',
          color: 'var(--chord)',
          paddingRight: name ? '0.35em' : 0,
          cursor: name && onChordTap ? 'pointer' : undefined,
          minHeight: '1.25em'
        }
      }, name || ' '), /*#__PURE__*/React.createElement("span", {
        style: {
          font: '400 1em/1.35 var(--font-sans)',
          color: 'var(--lyric)'
        }
      }, g.text || (hasChords ? ' ' : '')));
    })), showNotes && note && /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'italic 500 0.72em/1.35 var(--font-sans)',
        color: 'var(--note)',
        background: 'var(--note-bg)',
        padding: '1px 8px',
        borderRadius: 6,
        marginBottom: '0.15em'
      }
    }, note));
  }))), credits && /*#__PURE__*/React.createElement("footer", {
    style: {
      breakInside: 'avoid',
      font: 'var(--type-caption)',
      color: 'var(--text-tertiary)',
      paddingTop: 8,
      display: 'flex',
      flexDirection: 'column',
      gap: 2
    }
  }, credits.map((c, i) => /*#__PURE__*/React.createElement("span", {
    key: i
  }, c))));
}
Object.assign(__ds_scope, { ChordChart });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/ChordChart.jsx", error: String((e && e.message) || e) }); }

// components/music/ChordDiagram.jsx
try { (() => {
function ChordDiagram({
  name,
  frets = [],
  fingers = [],
  baseFret = 1,
  barre,
  width = 120,
  showName = true
}) {
  const strings = 6,
    rows = 5,
    pad = 14,
    top = 22;
  const gw = width - pad * 2,
    cell = gw / (strings - 1),
    rowH = cell * 1.15,
    gh = rowH * rows;
  const H = top + gh + 14;
  const x = i => pad + i * cell,
    y = f => top + (f - baseFret + 0.5) * rowH;
  return /*#__PURE__*/React.createElement("figure", {
    style: {
      margin: 0,
      display: 'inline-flex',
      flexDirection: 'column',
      alignItems: 'center',
      gap: 6
    }
  }, showName && /*#__PURE__*/React.createElement("figcaption", {
    style: {
      font: '700 20px/1 var(--font-sans)',
      color: 'var(--chord)'
    }
  }, name), /*#__PURE__*/React.createElement("svg", {
    width: width,
    height: H,
    viewBox: '0 0 ' + width + ' ' + H,
    role: "img",
    "aria-label": name + ' chord diagram'
  }, baseFret === 1 ? /*#__PURE__*/React.createElement("rect", {
    x: pad - 1,
    y: top - 4,
    width: gw + 2,
    height: 4,
    rx: 1,
    fill: "var(--text-primary)"
  }) : /*#__PURE__*/React.createElement("text", {
    x: 2,
    y: top + rowH * 0.62,
    fontSize: 11,
    fontFamily: "var(--font-sans)",
    fill: "var(--text-secondary)"
  }, baseFret, "fr"), Array.from({
    length: rows + 1
  }, (_, r) => /*#__PURE__*/React.createElement("line", {
    key: 'r' + r,
    x1: pad,
    x2: pad + gw,
    y1: top + r * rowH,
    y2: top + r * rowH,
    stroke: "var(--border-strong)",
    strokeWidth: 1
  })), Array.from({
    length: strings
  }, (_, s) => /*#__PURE__*/React.createElement("line", {
    key: 's' + s,
    x1: x(s),
    x2: x(s),
    y1: top,
    y2: top + gh,
    stroke: "var(--text-secondary)",
    strokeWidth: 1.2
  })), barre && /*#__PURE__*/React.createElement("rect", {
    x: x(barre.from) - cell * 0.32,
    y: y(barre.fret) - cell * 0.32,
    width: x(barre.to) - x(barre.from) + cell * 0.64,
    height: cell * 0.64,
    rx: cell * 0.32,
    fill: "var(--accent)"
  }), frets.map((f, s) => {
    if (f === 'x' || f === -1) return /*#__PURE__*/React.createElement("text", {
      key: s,
      x: x(s),
      y: top - 9,
      textAnchor: "middle",
      fontSize: 11,
      fontWeight: 600,
      fontFamily: "var(--font-sans)",
      fill: "var(--text-tertiary)"
    }, "\xD7");
    if (f === 0) return /*#__PURE__*/React.createElement("circle", {
      key: s,
      cx: x(s),
      cy: top - 12,
      r: 3.6,
      fill: "none",
      stroke: "var(--text-secondary)",
      strokeWidth: 1.3
    });
    return /*#__PURE__*/React.createElement("g", {
      key: s
    }, /*#__PURE__*/React.createElement("circle", {
      cx: x(s),
      cy: y(f),
      r: cell * 0.36,
      fill: "var(--accent)"
    }), fingers[s] ? /*#__PURE__*/React.createElement("text", {
      x: x(s),
      y: y(f) + 4,
      textAnchor: "middle",
      fontSize: cell * 0.42,
      fontWeight: 700,
      fontFamily: "var(--font-sans)",
      fill: "var(--text-on-accent)"
    }, fingers[s]) : null);
  })));
}
Object.assign(__ds_scope, { ChordDiagram });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/ChordDiagram.jsx", error: String((e && e.message) || e) }); }

// components/music/KeyPicker.jsx
try { (() => {
const KEYS = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
function KeyPicker({
  value,
  original,
  onChange
}) {
  const i = KEYS.indexOf(value);
  const step = d => onChange && onChange(KEYS[((i + d) % 12 + 12) % 12]);
  const small = {
    height: 40,
    border: 0,
    borderRadius: 12,
    background: 'var(--surface-sunken)',
    color: 'var(--text-primary)',
    font: '600 15px/1 var(--font-sans)',
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 6,
    cursor: 'pointer',
    flex: 1
  };
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 12
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'grid',
      gridTemplateColumns: 'repeat(6, minmax(0,1fr))',
      gap: 8
    }
  }, KEYS.map(k => {
    const on = k === value,
      orig = k === original;
    return /*#__PURE__*/React.createElement("button", {
      key: k,
      type: "button",
      onClick: () => onChange && onChange(k),
      "aria-pressed": on,
      style: {
        height: 52,
        borderRadius: 14,
        border: 0,
        cursor: 'pointer',
        position: 'relative',
        background: on ? 'var(--accent)' : 'var(--surface-card)',
        color: on ? 'var(--text-on-accent)' : 'var(--text-primary)',
        boxShadow: on ? 'var(--shadow-accent)' : orig ? 'inset 0 0 0 1.5px var(--accent)' : 'inset 0 0 0 1px var(--border-subtle)',
        font: '700 19px/1 var(--font-sans)',
        transition: 'background var(--dur-fast)'
      }
    }, k, orig && /*#__PURE__*/React.createElement("span", {
      style: {
        position: 'absolute',
        left: 0,
        right: 0,
        bottom: 5,
        font: '600 8.5px/1 var(--font-sans)',
        letterSpacing: '.04em',
        textTransform: 'uppercase',
        color: on ? 'var(--text-on-accent)' : 'var(--accent)'
      }
    }, "Orig"));
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 8
    }
  }, /*#__PURE__*/React.createElement("button", {
    type: "button",
    style: small,
    onClick: () => step(-1)
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "minus",
    size: 16
  }), "\xBD step"), /*#__PURE__*/React.createElement("button", {
    type: "button",
    style: {
      ...small,
      color: 'var(--accent)'
    },
    onClick: () => onChange && onChange(original),
    disabled: value === original
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "rotate-ccw",
    size: 16
  }), "Original"), /*#__PURE__*/React.createElement("button", {
    type: "button",
    style: small,
    onClick: () => step(1)
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "plus",
    size: 16
  }), "\xBD step")));
}
Object.assign(__ds_scope, { KeyPicker });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/KeyPicker.jsx", error: String((e && e.message) || e) }); }

// components/music/MetronomeBar.jsx
try { (() => {
function MetronomeBar({
  bpm = 72,
  teamBpm,
  time = '4/4',
  playing,
  beat = -1,
  onToggle,
  onTempo,
  onTap,
  autoScroll,
  onAutoScroll,
  countIn
}) {
  const beats = parseInt(time, 10) || 4;
  const sm = {
    width: 32,
    height: 32,
    borderRadius: '50%',
    border: 0,
    background: 'var(--surface-sunken)',
    color: 'var(--text-primary)',
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    cursor: 'pointer',
    padding: 0
  };
  const personal = teamBpm != null && teamBpm !== bpm;
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 8,
      padding: 10,
      borderRadius: 26,
      background: 'var(--surface-glass)',
      backdropFilter: 'var(--blur-glass)',
      WebkitBackdropFilter: 'var(--blur-glass)',
      boxShadow: 'var(--shadow-raised), inset 0 0 0 0.5px var(--border-subtle)'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 10
    }
  }, /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": playing ? 'Stop click' : 'Start click',
    onClick: onToggle,
    style: {
      width: 48,
      height: 48,
      borderRadius: '50%',
      border: 0,
      background: 'var(--accent)',
      color: 'var(--text-on-accent)',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      cursor: 'pointer',
      boxShadow: 'var(--shadow-accent)',
      flexShrink: 0
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: playing ? 'pause' : 'play',
    size: 22
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      display: 'flex',
      flexDirection: 'column',
      gap: 6,
      minWidth: 0
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.BeatLights, {
    beats: beats,
    current: playing ? beat : -1,
    size: 9
  }), /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-caption)',
      color: personal ? 'var(--warning-soft-text)' : 'var(--text-secondary)',
      whiteSpace: 'nowrap',
      overflow: 'hidden',
      textOverflow: 'ellipsis'
    }
  }, countIn ? 'Count-in…' : personal ? 'Practising at ' + bpm + ', team tempo ' + teamBpm : time + ' · team tempo')), /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": "Slower",
    style: sm,
    onClick: () => onTempo && onTempo(bpm - 1)
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "minus",
    size: 15
  })), /*#__PURE__*/React.createElement("span", {
    style: {
      minWidth: 38,
      textAlign: 'center',
      font: '700 20px/1 var(--font-sans)',
      fontVariantNumeric: 'tabular-nums',
      color: 'var(--text-primary)'
    }
  }, bpm, /*#__PURE__*/React.createElement("span", {
    style: {
      display: 'block',
      font: '600 9px/1.4 var(--font-sans)',
      color: 'var(--text-tertiary)',
      letterSpacing: '.06em'
    }
  }, "BPM")), /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": "Faster",
    style: sm,
    onClick: () => onTempo && onTempo(bpm + 1)
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "plus",
    size: 15
  }))), (onTap || onAutoScroll) && /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 6
    }
  }, onTap && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onTap,
    style: {
      flex: 1,
      height: 32,
      border: 0,
      borderRadius: 999,
      background: 'var(--surface-sunken)',
      color: 'var(--text-primary)',
      font: '600 13px/1 var(--font-sans)',
      cursor: 'pointer'
    }
  }, "Tap tempo"), onAutoScroll && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onAutoScroll,
    "aria-pressed": !!autoScroll,
    style: {
      flex: 1,
      height: 32,
      border: 0,
      borderRadius: 999,
      background: autoScroll ? 'var(--accent-soft)' : 'var(--surface-sunken)',
      color: autoScroll ? 'var(--accent-soft-text)' : 'var(--text-primary)',
      font: '600 13px/1 var(--font-sans)',
      cursor: 'pointer',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 6
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "arrow-down-to-line",
    size: 14
  }), "Auto-scroll"), personal && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: () => onTempo && onTempo(teamBpm),
    style: {
      flex: 1,
      height: 32,
      border: 0,
      borderRadius: 999,
      background: 'var(--warning-soft)',
      color: 'var(--warning-soft-text)',
      font: '600 13px/1 var(--font-sans)',
      cursor: 'pointer'
    }
  }, "Team tempo")));
}
Object.assign(__ds_scope, { MetronomeBar });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/MetronomeBar.jsx", error: String((e && e.message) || e) }); }

// components/music/ReadyCheck.jsx
try { (() => {
function ReadyCheck({
  ready,
  onToggle,
  label = true,
  size = 'md'
}) {
  const h = size === 'lg' ? 56 : 44;
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-pressed": !!ready,
    onClick: () => onToggle && onToggle(!ready),
    style: {
      height: h,
      padding: label ? '0 18px 0 8px' : 0,
      width: label ? undefined : h,
      borderRadius: 999,
      border: 0,
      cursor: 'pointer',
      display: 'inline-flex',
      alignItems: 'center',
      gap: 10,
      background: ready ? 'var(--accent-soft)' : 'var(--surface-sunken)',
      color: ready ? 'var(--accent-soft-text)' : 'var(--text-primary)',
      font: '600 16px/1 var(--font-sans)',
      transition: 'background var(--dur-base)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      width: h - 16,
      height: h - 16,
      borderRadius: '50%',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      margin: label ? 0 : 'auto',
      background: ready ? 'var(--ready)' : 'var(--surface-card)',
      boxShadow: ready ? 'none' : 'inset 0 0 0 1.5px var(--linen-300)',
      color: '#fff',
      transform: ready ? 'scale(1)' : 'scale(.92)',
      transition: 'transform var(--dur-slow) var(--ease-spring), background var(--dur-base)'
    }
  }, ready && /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "check",
    size: (h - 16) * 0.55
  })), label && (ready ? 'Ready' : 'Mark ready'));
}
Object.assign(__ds_scope, { ReadyCheck });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/ReadyCheck.jsx", error: String((e && e.message) || e) }); }

// components/music/TempoPanel.jsx
try { (() => {
const NAMES = [[40, 'Grave'], [60, 'Largo'], [66, 'Larghetto'], [76, 'Adagio'], [108, 'Andante'], [120, 'Moderato'], [156, 'Allegro'], [176, 'Vivace'], [200, 'Presto'], [999, 'Prestissimo']];
function tempoName(bpm) {
  for (const [m, n] of NAMES) if (bpm < m) return n;
  return 'Prestissimo';
}
function Chip({
  children,
  tone
}) {
  return /*#__PURE__*/React.createElement("span", {
    style: {
      height: 26,
      padding: '0 10px',
      borderRadius: 999,
      display: 'inline-flex',
      alignItems: 'center',
      gap: 5,
      background: tone === 'warn' ? 'var(--warning-soft)' : 'var(--surface-sunken)',
      color: tone === 'warn' ? 'var(--warning-soft-text)' : 'var(--text-secondary)',
      font: '600 12px/1 var(--font-sans)',
      whiteSpace: 'nowrap'
    }
  }, children);
}
function Round({
  icon,
  label,
  onClick,
  size,
  filled,
  disabled
}) {
  return /*#__PURE__*/React.createElement("button", {
    type: "button",
    "aria-label": label,
    title: label,
    onClick: onClick,
    disabled: disabled,
    style: {
      width: size,
      height: size,
      borderRadius: '50%',
      border: 0,
      padding: 0,
      flexShrink: 0,
      cursor: disabled ? 'default' : 'pointer',
      opacity: disabled ? 0.3 : 1,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: filled ? 'var(--accent)' : 'var(--surface-sunken)',
      color: filled ? 'var(--text-on-accent)' : 'var(--text-primary)',
      boxShadow: filled ? 'var(--shadow-accent)' : 'none'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: icon,
    size: Math.round(size * 0.42)
  }));
}
function TempoPanel({
  title,
  feel,
  bpm = 72,
  teamBpm,
  time = '4/4',
  subdivision,
  countIn,
  playing,
  beat = -1,
  size = 'md',
  locked,
  onToggle,
  onTempo,
  onTap,
  onPrev,
  onNext,
  nextLabel,
  onSaveTeam,
  accessory,
  style
}) {
  const beats = parseInt(time, 10) || 4;
  const lg = size === 'lg';
  const personal = teamBpm != null && teamBpm !== bpm;
  const cellH = lg ? 34 : 22;
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: lg ? 16 : 10,
      padding: lg ? 20 : 14,
      borderRadius: lg ? 28 : 24,
      background: 'var(--surface-raised)',
      boxShadow: 'var(--shadow-raised), inset 0 0 0 0.5px var(--border-subtle)',
      ...style
    }
  }, (title || accessory) && /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 10
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      minWidth: 0
    }
  }, title && /*#__PURE__*/React.createElement("div", {
    style: {
      font: (lg ? '800 24px/1.15 ' : '700 18px/1.2 ') + 'var(--font-sans)',
      color: 'var(--text-primary)',
      whiteSpace: 'nowrap',
      overflow: 'hidden',
      textOverflow: 'ellipsis'
    }
  }, title), feel && /*#__PURE__*/React.createElement("div", {
    style: {
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)',
      marginTop: 2
    }
  }, feel)), accessory), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'grid',
      gridTemplateColumns: 'repeat(' + beats + ', minmax(0,1fr))',
      gap: 6
    },
    "aria-hidden": "true"
  }, Array.from({
    length: beats
  }, (_, i) => {
    const on = playing && i === beat,
      first = i === 0;
    return /*#__PURE__*/React.createElement("span", {
      key: i,
      style: {
        height: cellH,
        borderRadius: lg ? 12 : 9,
        background: on ? first ? 'var(--dawn-400)' : 'var(--accent)' : 'var(--surface-sunken)',
        boxShadow: first && !on ? 'inset 0 3px 0 var(--dawn-400)' : 'none',
        transition: on ? 'none' : 'background 160ms ease-out'
      }
    });
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 12
    }
  }, !locked && /*#__PURE__*/React.createElement(Round, {
    icon: "minus",
    label: "Slower",
    size: lg ? 52 : 40,
    onClick: () => onTempo && onTempo(bpm - 1)
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      display: 'flex',
      flexDirection: 'column',
      alignItems: 'center',
      gap: 4
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 ' + (lg ? 72 : 48) + 'px/0.95 var(--font-sans)',
      letterSpacing: '-.03em',
      fontVariantNumeric: 'tabular-nums',
      color: personal ? 'var(--warning-soft-text)' : 'var(--text-primary)'
    }
  }, bpm), /*#__PURE__*/React.createElement("span", {
    style: {
      font: '600 11px/1 var(--font-sans)',
      letterSpacing: '.1em',
      textTransform: 'uppercase',
      color: 'var(--text-tertiary)'
    }
  }, "BPM \xB7 ", tempoName(bpm))), !locked && /*#__PURE__*/React.createElement(Round, {
    icon: "plus",
    label: "Faster",
    size: lg ? 52 : 40,
    onClick: () => onTempo && onTempo(bpm + 1)
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexWrap: 'wrap',
      justifyContent: 'center',
      gap: 6
    }
  }, /*#__PURE__*/React.createElement(Chip, null, time), subdivision && /*#__PURE__*/React.createElement(Chip, null, subdivision), countIn ? /*#__PURE__*/React.createElement(Chip, null, countIn, "-bar count-in") : null, personal && /*#__PURE__*/React.createElement(Chip, {
    tone: "warn"
  }, "Team tempo ", teamBpm)), personal && !locked && /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 6
    }
  }, /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: () => onTempo && onTempo(teamBpm),
    style: {
      flex: 1,
      height: 32,
      border: 0,
      borderRadius: 999,
      background: 'var(--surface-sunken)',
      color: 'var(--text-primary)',
      font: '600 13px/1 var(--font-sans)',
      cursor: 'pointer'
    }
  }, "Back to ", teamBpm), onSaveTeam && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onSaveTeam,
    style: {
      flex: 1,
      height: 32,
      border: 0,
      borderRadius: 999,
      background: 'var(--accent-soft)',
      color: 'var(--accent-soft-text)',
      font: '600 13px/1 var(--font-sans)',
      cursor: 'pointer'
    }
  }, "Save ", bpm, " for team")), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      gap: lg ? 18 : 12
    }
  }, onPrev !== undefined && /*#__PURE__*/React.createElement(Round, {
    icon: "skip-back",
    label: "Previous song",
    size: lg ? 52 : 40,
    onClick: onPrev,
    disabled: !onPrev
  }), onTap && !locked && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onTap,
    style: {
      height: lg ? 52 : 40,
      padding: '0 18px',
      borderRadius: 999,
      border: 0,
      background: 'var(--surface-sunken)',
      color: 'var(--text-primary)',
      font: '600 15px/1 var(--font-sans)',
      cursor: 'pointer'
    }
  }, "Tap"), /*#__PURE__*/React.createElement(Round, {
    icon: playing ? 'square' : 'play',
    label: playing ? 'Stop click' : 'Start click',
    size: lg ? 76 : 56,
    filled: true,
    onClick: onToggle
  }), onNext !== undefined && /*#__PURE__*/React.createElement(Round, {
    icon: "skip-forward",
    label: "Next song",
    size: lg ? 52 : 40,
    onClick: onNext,
    disabled: !onNext
  })), nextLabel && /*#__PURE__*/React.createElement("div", {
    style: {
      textAlign: 'center',
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)'
    }
  }, "Next: ", nextLabel));
}
Object.assign(__ds_scope, { tempoName, TempoPanel });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/music/TempoPanel.jsx", error: String((e && e.message) || e) }); }

// components/navigation/NavBar.jsx
try { (() => {
function NavBar({
  title,
  eyebrow,
  large = true,
  backLabel,
  onBack,
  leading,
  trailing,
  safeTop = 0,
  children
}) {
  const back = onBack && /*#__PURE__*/React.createElement("button", {
    type: "button",
    onClick: onBack,
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 2,
      border: 0,
      background: 'none',
      padding: '0 8px 0 0',
      height: 44,
      color: 'var(--accent)',
      font: 'var(--type-body)',
      cursor: 'pointer'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "chevron-left",
    size: 24
  }), backLabel);
  return /*#__PURE__*/React.createElement("header", {
    style: {
      paddingTop: safeTop,
      display: 'flex',
      flexDirection: 'column'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      height: 'var(--navbar-height)',
      display: 'flex',
      alignItems: 'center',
      gap: 8,
      padding: '0 12px'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      display: 'flex',
      alignItems: 'center',
      gap: 8
    }
  }, back, leading), !large && /*#__PURE__*/React.createElement("div", {
    style: {
      font: 'var(--type-headline)',
      color: 'var(--text-primary)',
      textAlign: 'center',
      whiteSpace: 'nowrap',
      overflow: 'hidden',
      textOverflow: 'ellipsis',
      maxWidth: '55%'
    }
  }, title), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'flex-end',
      gap: 8
    }
  }, trailing)), large && /*#__PURE__*/React.createElement("div", {
    style: {
      padding: '2px var(--screen-margin) 10px',
      display: 'flex',
      flexDirection: 'column',
      gap: 2
    }
  }, eyebrow && /*#__PURE__*/React.createElement("span", {
    style: {
      font: 'var(--type-overline)',
      letterSpacing: 'var(--tracking-overline)',
      textTransform: 'uppercase',
      color: 'var(--accent)'
    }
  }, eyebrow), /*#__PURE__*/React.createElement("h1", {
    style: {
      margin: 0,
      font: 'var(--type-display-l)',
      letterSpacing: 'var(--tracking-display)',
      color: 'var(--text-primary)'
    }
  }, title)), children);
}
Object.assign(__ds_scope, { NavBar });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/navigation/NavBar.jsx", error: String((e && e.message) || e) }); }

// components/navigation/Sheet.jsx
try { (() => {
function Sheet({
  open,
  title,
  onClose,
  detent = 'auto',
  children,
  footer
}) {
  const [shown, setShown] = React.useState(false);
  React.useEffect(() => {
    if (open) {
      const r = requestAnimationFrame(() => setShown(true));
      return () => cancelAnimationFrame(r);
    }
    setShown(false);
  }, [open]);
  if (!open) return null;
  const h = detent === 'large' ? '92%' : detent === 'medium' ? '55%' : undefined;
  return /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'absolute',
      inset: 0,
      zIndex: 40,
      display: 'flex',
      flexDirection: 'column',
      justifyContent: 'flex-end'
    }
  }, /*#__PURE__*/React.createElement("div", {
    onClick: onClose,
    style: {
      position: 'absolute',
      inset: 0,
      background: 'var(--overlay-scrim)',
      opacity: shown ? 1 : 0,
      transition: 'opacity var(--dur-base)'
    }
  }), /*#__PURE__*/React.createElement("div", {
    role: "dialog",
    "aria-label": typeof title === 'string' ? title : undefined,
    style: {
      position: 'relative',
      height: h,
      maxHeight: '92%',
      display: 'flex',
      flexDirection: 'column',
      background: 'var(--surface-raised)',
      borderRadius: 'var(--radius-sheet) var(--radius-sheet) 0 0',
      boxShadow: 'var(--shadow-sheet)',
      transform: shown ? 'none' : 'translateY(100%)',
      transition: 'transform var(--dur-slow) var(--ease-out)',
      paddingBottom: 34
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      width: 36,
      height: 5,
      borderRadius: 3,
      background: 'var(--border-strong)',
      margin: '6px auto 0'
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      padding: '6px 12px 8px 20px',
      gap: 8
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      font: 'var(--type-title3)',
      color: 'var(--text-primary)'
    }
  }, title), onClose && /*#__PURE__*/React.createElement(__ds_scope.IconButton, {
    icon: "x",
    label: "Close",
    variant: "secondary",
    size: 32,
    onClick: onClose
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      overflow: 'auto',
      padding: '4px 20px 8px'
    }
  }, children), footer && /*#__PURE__*/React.createElement("div", {
    style: {
      padding: '8px 20px 0'
    }
  }, footer)));
}
Object.assign(__ds_scope, { Sheet });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/navigation/Sheet.jsx", error: String((e && e.message) || e) }); }

// components/groups/LeaveSheet.jsx
try { (() => {
function LeaveSheet({
  open,
  onClose,
  groupName = 'the group',
  onlyLeader,
  onLeave,
  onHandOver
}) {
  const items = onlyLeader ? ['You are the only leader.', 'Hand the group to another member first, then leave.'] : ['Your own songs stay yours.', 'Songs you added stay with the group, as its copies.', "Its songs, dates and feed leave this phone."];
  return /*#__PURE__*/React.createElement(__ds_scope.Sheet, {
    open: open,
    onClose: onClose,
    title: 'Leave ' + groupName + '?'
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 14,
      padding: '0 4px'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 10
    }
  }, items.map(t => /*#__PURE__*/React.createElement("span", {
    key: t,
    style: {
      display: 'flex',
      gap: 10,
      alignItems: 'flex-start',
      font: 'var(--type-body)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      color: 'var(--text-tertiary)',
      paddingTop: 1
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "dot",
    size: 20
  })), t))), onlyLeader ? /*#__PURE__*/React.createElement(__ds_scope.Button, {
    size: "lg",
    full: true,
    onClick: onHandOver
  }, "Hand over first") : /*#__PURE__*/React.createElement(__ds_scope.Button, {
    size: "lg",
    variant: "destructive",
    full: true,
    onClick: onLeave
  }, "Leave"), /*#__PURE__*/React.createElement("span", {
    style: {
      textAlign: 'center',
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)'
    }
  }, "Join again any time with a new code.")));
}
Object.assign(__ds_scope, { LeaveSheet });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/LeaveSheet.jsx", error: String((e && e.message) || e) }); }

// components/groups/PlusSheet.jsx
try { (() => {
function PlusSheet({
  open,
  onClose,
  state = 'idle',
  onBuy,
  onRestore
}) {
  const bought = state === 'bought';
  const items = ['Unlimited songs of your own', 'Sync and backup on iPhone and iPad', 'Group songs never count toward the 30'];
  return /*#__PURE__*/React.createElement(__ds_scope.Sheet, {
    open: open,
    onClose: onClose,
    title: "Praise Lineup Plus"
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 14,
      padding: '0 4px'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 10
    }
  }, items.map(t => /*#__PURE__*/React.createElement("span", {
    key: t,
    style: {
      display: 'flex',
      gap: 10,
      alignItems: 'center',
      font: 'var(--type-body)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      color: 'var(--accent)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "check",
    size: 20
  })), t))), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 12,
      padding: '14px 16px',
      borderRadius: 16,
      background: 'var(--accent-soft)',
      boxShadow: 'inset 0 0 0 1.5px var(--accent)'
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      font: '700 26px/1 var(--font-sans)',
      color: 'var(--text-primary)'
    }
  }, "$14.99"), /*#__PURE__*/React.createElement("span", {
    style: {
      flex: 1,
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)'
    }
  }, "Once. Yours to keep, no renewals.")), bought ? /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 8,
      alignItems: 'center',
      justifyContent: 'center',
      height: 56,
      borderRadius: 999,
      background: 'var(--surface-sunken)',
      font: '600 17px/1 var(--font-sans)',
      color: 'var(--accent)'
    }
  }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
    name: "circle-check",
    size: 20
  }), "Plus is yours") : /*#__PURE__*/React.createElement(__ds_scope.Button, {
    size: "lg",
    full: true,
    disabled: state === 'buying',
    onClick: onBuy
  }, state === 'buying' ? 'Buying…' : 'Buy Plus'), !bought && /*#__PURE__*/React.createElement(__ds_scope.Button, {
    variant: "plain",
    full: true,
    onClick: onRestore
  }, "Restore purchase"), state === 'restore-none' && /*#__PURE__*/React.createElement("span", {
    style: {
      textAlign: 'center',
      font: 'var(--type-footnote)',
      color: 'var(--text-secondary)'
    }
  }, "No Plus purchase found for this Apple ID."), /*#__PURE__*/React.createElement("span", {
    style: {
      textAlign: 'center',
      font: 'var(--type-footnote)',
      color: 'var(--text-tertiary)'
    }
  }, "Churches stay free. Anyone joins any group free.")));
}
Object.assign(__ds_scope, { PlusSheet });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/groups/PlusSheet.jsx", error: String((e && e.message) || e) }); }

// components/navigation/TabBar.jsx
try { (() => {
function TabBar({
  tabs,
  active,
  onChange,
  style
}) {
  return /*#__PURE__*/React.createElement("nav", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 2,
      padding: 4,
      height: 62,
      borderRadius: 'var(--radius-pill)',
      background: 'var(--surface-glass)',
      backdropFilter: 'var(--blur-glass)',
      WebkitBackdropFilter: 'var(--blur-glass)',
      boxShadow: 'var(--shadow-raised), inset 0 0 0 0.5px var(--border-subtle)',
      ...style
    }
  }, tabs.map(t => {
    const on = t.id === active;
    return /*#__PURE__*/React.createElement("button", {
      key: t.id,
      type: "button",
      onClick: () => onChange && onChange(t.id),
      "aria-current": on ? 'page' : undefined,
      style: {
        flex: 1,
        height: 54,
        border: 0,
        borderRadius: 'var(--radius-pill)',
        cursor: 'pointer',
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 3,
        background: on ? 'var(--accent-soft)' : 'transparent',
        color: on ? 'var(--accent)' : 'var(--text-primary)',
        transition: 'background var(--dur-base) var(--ease-out)',
        position: 'relative'
      }
    }, /*#__PURE__*/React.createElement(__ds_scope.Icon, {
      name: t.icon,
      size: 23
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 10px/1 var(--font-sans)'
      }
    }, t.label), t.badge ? /*#__PURE__*/React.createElement("span", {
      style: {
        position: 'absolute',
        top: 5,
        left: '56%',
        minWidth: 16,
        height: 16,
        padding: '0 4px',
        borderRadius: 8,
        background: 'var(--red-500)',
        color: '#fff',
        font: '700 10px/16px var(--font-sans)'
      }
    }, t.badge) : null);
  }));
}
Object.assign(__ds_scope, { TabBar });
})(); } catch (e) { __ds_ns.__errors.push({ path: "components/navigation/TabBar.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/App.jsx
try { (() => {
(() => {
  const {
    TabBar
  } = window.PraiseLineupDesignSystem_3c8864;
  const tabsFor = M => [{
    id: 'sunday',
    label: M.tab,
    icon: M.tabIcon
  }, {
    id: 'library',
    label: 'Library',
    icon: 'library-big'
  }, {
    id: 'tools',
    label: 'Tools',
    icon: 'audio-lines'
  }, {
    id: 'team',
    label: M.tab4,
    icon: M.groups.length === 1 ? 'users' : 'users-round',
    badge: M.groups.length ? 2 : undefined
  }];
  function usePraiseState(viewAs, scheduled) {
    const leader = viewAs === 'Leader';
    const me = leader ? 'Anna Visser' : 'Daniel Bakker';
    const [ready, setReadyMap] = React.useState({
      holy: true,
      fount: true,
      river: true,
      wayfaring: true
    });
    const [theme, setTheme] = React.useState('Automatic');
    const [scheduleState, setSchedule] = React.useState(PL.schedule);
    const setReady = (id, v) => setReadyMap(r => ({
      ...r,
      [id]: v
    }));
    const schedule = scheduleState.map((s, i) => i === 0 && !scheduled ? {
      ...s,
      assign: Object.fromEntries(Object.entries(s.assign).map(([r, p]) => [r, p === me ? r === 'Leader' ? 'Daniel Bakker' : 'Sam Mulder' : p]))
    } : s);
    const myRoles = Object.entries(schedule[0].assign).filter(([, p]) => p === me).map(([r]) => r);
    const nextS = schedule.slice(1).find(s => Object.values(s.assign).includes(me));
    const nextMine = nextS ? nextS.date + ' on ' + Object.entries(nextS.assign).filter(([r, p]) => p === me && r !== 'Leader').map(([r]) => r.toLowerCase()).join(', ') : null;
    return {
      leader,
      me,
      ready,
      setReady,
      theme,
      setTheme,
      schedule,
      setSchedule,
      myRoles,
      nextMine
    };
  }
  function HomeFor({
    go,
    st,
    announce
  }) {
    const id = window.PL.mode().id;
    if (id === 'Just me') return /*#__PURE__*/React.createElement(PracticeScreen, {
      go: go,
      ready: st.ready
    });
    if (id === 'Band') return /*#__PURE__*/React.createElement(NextGigScreen, {
      go: go,
      ready: st.ready,
      announce: announce
    });
    if (id === 'Band + church') return /*#__PURE__*/React.createElement(LineupScreen, {
      go: go,
      ready: st.ready
    });
    return /*#__PURE__*/React.createElement(SundayScreen, {
      go: go,
      ready: st.ready,
      announce: announce,
      myRoles: st.myRoles,
      nextMine: st.nextMine,
      leader: st.leader,
      me: st.me
    });
  }
  function PraiseApp({
    route,
    setRoute,
    viewAs = 'Leader',
    announce = true,
    scheduled = true
  }) {
    const st = usePraiseState(viewAs, scheduled);
    const go = (screen, arg) => setRoute({
      ...route,
      screen,
      arg,
      from: route.screen
    });
    const tab = ['sunday', 'library', 'tools', 'team'].includes(route.screen) ? route.screen : null;
    const back = () => setRoute({
      screen: route.from && route.from !== route.screen ? route.from : 'sunday'
    });
    let body;
    switch (route.screen) {
      case 'welcome':
        body = /*#__PURE__*/React.createElement(WelcomeScreen, {
          key: route.arg || 'w',
          initial: route.arg,
          done: () => setRoute({
            screen: 'sunday'
          })
        });
        break;
      case 'church-home':
        body = /*#__PURE__*/React.createElement(SundayScreen, {
          go: go,
          ready: st.ready,
          announce: announce,
          myRoles: st.myRoles,
          nextMine: st.nextMine,
          leader: st.leader,
          me: st.me,
          back: back
        });
        break;
      case 'song':
        body = /*#__PURE__*/React.createElement(SongScreen, {
          key: route.arg,
          songId: route.arg,
          back: back,
          ready: st.ready,
          setReady: st.setReady
        });
        break;
      case 'merge':
        body = /*#__PURE__*/React.createElement(MergeScreen, {
          back: () => setRoute({
            screen: 'library'
          }),
          onSaved: id => setRoute({
            screen: 'song',
            arg: id,
            from: 'library'
          })
        });
        break;
      case 'stage':
        body = /*#__PURE__*/React.createElement(StageScreen, {
          exit: back
        });
        break;
      case 'library':
        body = /*#__PURE__*/React.createElement(LibraryScreen, {
          go: go
        });
        break;
      case 'tools':
        body = /*#__PURE__*/React.createElement(ToolsScreen, null);
        break;
      case 'team':
        {
          const M = window.PL.mode();
          const g = M.groups.length === 1 ? M.groups[0] : route.arg === 'band' || route.arg === 'church' ? route.arg : null;
          const left = k => {
            const rest = M.groups.filter(x => x !== k);
            window.PL.setMode(rest.length === 2 ? 'Band + church' : rest[0] === 'band' ? 'Band' : rest[0] === 'church' ? 'Church' : 'Just me');
            setRoute({
              screen: 'sunday'
            });
          };
          const toList = M.groups.length > 1 ? () => setRoute({
            screen: 'team'
          }) : undefined;
          body = g === 'band' ? /*#__PURE__*/React.createElement(BandScreen, {
            key: "band",
            back: toList,
            onLeft: left
          }) : g === 'church' ? /*#__PURE__*/React.createElement(TeamScreen, {
            key: 'church' + (route.arg || ''),
            initial: route.arg === 'Schedule' ? 'Schedule' : undefined,
            schedule: st.schedule,
            setSchedule: st.setSchedule,
            me: st.me,
            leader: st.leader,
            back: toList,
            onLeft: left
          }) : /*#__PURE__*/React.createElement(GroupsScreen, {
            go: go,
            open: k => setRoute({
              screen: 'team',
              arg: k
            })
          });
          break;
        }
      case 'settings':
        body = /*#__PURE__*/React.createElement(SettingsScreen, {
          back: () => setRoute({
            screen: 'sunday'
          }),
          theme: st.theme,
          setTheme: st.setTheme,
          go: go
        });
        break;
      default:
        body = /*#__PURE__*/React.createElement(HomeFor, {
          go: go,
          st: st,
          announce: announce
        });
    }
    const dark = st.theme === 'Dark';
    return /*#__PURE__*/React.createElement("div", {
      "data-theme": dark ? 'dark' : undefined,
      style: {
        position: 'relative',
        height: '100%',
        background: route.screen === 'song' ? 'var(--surface-card)' : 'var(--bg-app)',
        color: 'var(--text-primary)',
        fontFamily: 'var(--font-sans)',
        overflow: 'hidden'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        height: '100%',
        overflow: 'auto'
      }
    }, body), tab && /*#__PURE__*/React.createElement(TabBar, {
      tabs: tabsFor(window.PL.mode()),
      active: tab,
      onChange: id => setRoute({
        screen: id
      }),
      style: {
        position: 'absolute',
        left: 14,
        right: 14,
        bottom: 22,
        zIndex: 20
      }
    }));
  }
  Object.assign(window, {
    PraiseApp,
    usePraiseState,
    HomeFor,
    tabsFor
  });
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/App.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/ClickHooks.jsx
try { (() => {
(() => {
  // Shared click + tap-tempo helpers for the UI kit (mock timing via setInterval).
  function useClick(bpm, time, playing) {
    const [beat, setBeat] = React.useState(-1);
    React.useEffect(() => {
      if (!playing) {
        setBeat(-1);
        return;
      }
      const n = parseInt(time, 10) || 4;
      let b = -1;
      const id = setInterval(() => {
        b = (b + 1) % n;
        setBeat(b);
      }, 60000 / bpm);
      return () => clearInterval(id);
    }, [bpm, time, playing]);
    return beat;
  }
  function useTap(setBpm) {
    const taps = React.useRef([]);
    return () => {
      const now = Date.now();
      taps.current = taps.current.filter(t => now - t < 2500).concat(now).slice(-5);
      if (taps.current.length > 1) {
        const d = (taps.current[taps.current.length - 1] - taps.current[0]) / (taps.current.length - 1);
        setBpm(Math.max(30, Math.min(250, Math.round(60000 / d))));
      }
    };
  }
  const part = () => window.PL && window.PL.part || 'Chords';
  Object.assign(window, {
    useClick,
    useTap,
    plPart: part
  });
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/ClickHooks.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/GroupsScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    ChoiceCard,
    SegmentedControl,
    PostCard,
    ListGroup,
    ListRow,
    Avatar,
    Button,
    IconButton,
    DateRow,
    LeaveSheet
  } = window.PraiseLineupDesignSystem_3c8864;
  function BandScreen({
    back,
    onLeft,
    initial
  }) {
    const [t, setT] = React.useState(initial || 'Feed');
    const [leave, setLeave] = React.useState(false);
    return /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        height: '100%',
        overflow: 'auto'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      eyebrow: "Band \xB7 4 people",
      title: "The Wanderers",
      backLabel: back ? 'Groups' : undefined,
      onBack: back,
      trailing: t === 'Feed' ? /*#__PURE__*/React.createElement(IconButton, {
        icon: "square-pen",
        label: "New post",
        variant: "tinted",
        size: 36
      }) : null
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 14px'
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      options: ['Feed', 'Schedule', 'Members'],
      value: t,
      onChange: setT
    }))), /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 120px',
        display: 'flex',
        flexDirection: 'column',
        gap: 12
      }
    }, t === 'Feed' && /*#__PURE__*/React.createElement(React.Fragment, null, /*#__PURE__*/React.createElement(PostCard, {
      type: "announcement",
      pinned: true,
      author: "Sam Mulder",
      role: "Leader \xB7 Guitar",
      time: "2h",
      body: "Load-in at 19:00 on Friday. Bring the small kit."
    }), /*#__PURE__*/React.createElement(PostCard, {
      type: "note",
      author: "Lotte Smit",
      role: "Vocals",
      time: "Yesterday",
      body: "New intro for Rising Sun: four bars of guitar alone, then all in."
    })), t === 'Schedule' && /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "Coming up"
    }, /*#__PURE__*/React.createElement(DateRow, {
      weekday: "Fri",
      day: "6",
      title: "De Kroeg",
      kind: "Gig",
      subtitle: "2 sets \xB7 you: drums",
      group: null,
      highlight: true
    }), /*#__PURE__*/React.createElement(DateRow, {
      weekday: "Tue",
      day: "10",
      title: "Rehearsal",
      kind: "Rehearsal",
      subtitle: "Studio 3 \xB7 you: drums",
      group: null
    }), /*#__PURE__*/React.createElement(DateRow, {
      weekday: "Sat",
      day: "21",
      title: "A wedding",
      kind: "Gig",
      subtitle: "Amersfoort \xB7 1 set",
      group: null
    })), t === 'Members' && /*#__PURE__*/React.createElement(React.Fragment, null, /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "4 members",
      footer: "Invite with a link or the code K7Q-4MD."
    }, window.PL.bandPeople.map(p => /*#__PURE__*/React.createElement(ListRow, {
      key: p.name,
      title: p.name + (p.name === 'Ruth Jansen' ? ' (you)' : ''),
      subtitle: p.role,
      accessory: /*#__PURE__*/React.createElement(Avatar, {
        name: p.name,
        size: 32
      })
    }))), /*#__PURE__*/React.createElement(Button, {
      variant: "plain",
      full: true,
      style: {
        color: 'var(--danger)'
      },
      onClick: () => setLeave(true)
    }, "Leave The Wanderers"))), /*#__PURE__*/React.createElement(LeaveSheet, {
      open: leave,
      groupName: "The Wanderers",
      onClose: () => setLeave(false),
      onLeave: () => {
        setLeave(false);
        onLeft && onLeft('band');
      }
    }));
  }
  function GroupsScreen({
    go,
    open
  }) {
    const M = window.PL.mode();
    return /*#__PURE__*/React.createElement("div", null, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      title: "Groups"
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 10,
        padding: '0 16px 120px'
      }
    }, M.groups.map(g => {
      const G = window.PL.GROUPS[g];
      return /*#__PURE__*/React.createElement(ChoiceCard, {
        key: g,
        icon: G.icon,
        title: G.name,
        subtitle: G.sub,
        onClick: () => open(g)
      });
    }), !M.groups.length && /*#__PURE__*/React.createElement("p", {
      style: {
        margin: '0 4px 4px',
        font: 'var(--type-callout)',
        color: 'var(--text-secondary)'
      }
    }, "You're playing on your own. Start or join a band or church team any time."), /*#__PURE__*/React.createElement(PlayWithOthers, {
      go: go
    })));
  }
  Object.assign(window, {
    BandScreen,
    GroupsScreen
  });
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/GroupsScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/HomeScreens.jsx
try { (() => {
(() => {
  const {
    NavBar,
    Avatar,
    Banner,
    Card,
    Button,
    ListGroup,
    SongRow,
    ProgressRing,
    Icon,
    SetHeader,
    DateRow,
    FreeSongsMeter,
    PlusSheet,
    GroupTag
  } = window.PraiseLineupDesignSystem_3c8864;
  const avatar = go => /*#__PURE__*/React.createElement("button", {
    onClick: () => go('settings'),
    style: {
      border: 0,
      background: 'none',
      padding: 0,
      cursor: 'pointer'
    }
  }, /*#__PURE__*/React.createElement(Avatar, {
    name: "Ruth Jansen",
    size: 34
  }));
  const songRow = (go, ready) => (id, i) => {
    const s = window.PL.findSong(id);
    return /*#__PURE__*/React.createElement(SongRow, {
      key: id + i,
      index: i + 1,
      title: s.title,
      artist: s.artist,
      keyName: s.key,
      time: s.time,
      tempo: s.bpm,
      ready: !!ready[id],
      onClick: () => go('song', id)
    });
  };
  function ReadyCard({
    title,
    sub,
    left,
    total,
    people,
    peopleLine,
    onStage,
    eyebrow
  }) {
    return /*#__PURE__*/React.createElement(Card, {
      padding: 18,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16
      }
    }, eyebrow && /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-overline)',
        letterSpacing: 'var(--tracking-overline)',
        textTransform: 'uppercase',
        color: 'var(--accent)'
      }
    }, eyebrow), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 14
      }
    }, /*#__PURE__*/React.createElement(ProgressRing, {
      value: total - left,
      total: total,
      size: 56
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        minWidth: 0
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-headline)'
      }
    }, title), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-subhead)',
        color: 'var(--text-secondary)'
      }
    }, sub))), people && /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex'
      }
    }, people.map(([n, r], i) => /*#__PURE__*/React.createElement(Avatar, {
      key: n,
      name: n,
      size: 30,
      ring: true,
      ready: r,
      style: {
        marginLeft: i ? -6 : 0
      }
    }))), /*#__PURE__*/React.createElement("span", {
      style: {
        flex: 1,
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, peopleLine)), /*#__PURE__*/React.createElement(Button, {
      size: "lg",
      icon: "play",
      full: true,
      onClick: onStage
    }, "Start stage mode"));
  }
  function PlayWithOthers({
    go
  }) {
    return /*#__PURE__*/React.createElement(Card, {
      variant: "tint",
      padding: 16,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: '700 19px/1.2 var(--font-sans)',
        color: 'var(--accent-soft-text)'
      }
    }, "Play with others"), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-subhead)',
        color: 'var(--text-primary)'
      }
    }, "Start a band or a church team, or join one with a code. Joining is always free."), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexWrap: 'wrap',
        gap: 8
      }
    }, /*#__PURE__*/React.createElement(Button, {
      size: "sm",
      variant: "secondary",
      icon: "music-2",
      onClick: () => go('welcome', 'band-new')
    }, "Start a band"), /*#__PURE__*/React.createElement(Button, {
      size: "sm",
      variant: "secondary",
      icon: "church",
      onClick: () => go('welcome', 'church-new')
    }, "Create a church team"), /*#__PURE__*/React.createElement(Button, {
      size: "sm",
      variant: "secondary",
      icon: "ticket",
      onClick: () => go('welcome', 'join')
    }, "Join with a code")));
  }
  function PracticeScreen({
    go,
    ready
  }) {
    const [plus, setPlus] = React.useState(false);
    return /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        minHeight: '100%'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      eyebrow: "Your songs",
      title: "Practice",
      trailing: avatar(go)
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16,
        padding: '0 16px 120px'
      }
    }, /*#__PURE__*/React.createElement(Card, {
      padding: 16
    }, /*#__PURE__*/React.createElement(FreeSongsMeter, {
      used: 8,
      onPlus: () => setPlus(true)
    })), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "Keep practising"
    }, ['wayfaring', 'scarborough', 'grace'].map(songRow(go, ready))), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "Lineups"
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: 16,
        display: 'flex',
        flexDirection: 'column',
        gap: 4
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-headline)'
      }
    }, "Open mic, Friday"), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-subhead)',
        color: 'var(--text-secondary)'
      }
    }, "5 songs \xB7 about 20 minutes"), /*#__PURE__*/React.createElement(Button, {
      size: "md",
      icon: "play",
      full: true,
      style: {
        marginTop: 10
      },
      onClick: () => {
        window.PL.stageSet = {
          ids: window.PL.openMic
        };
        go('stage');
      }
    }, "Start stage mode"))), /*#__PURE__*/React.createElement(PlayWithOthers, {
      go: go
    })), /*#__PURE__*/React.createElement(PlusSheet, {
      open: plus,
      onClose: () => setPlus(false)
    }));
  }
  function NextGigScreen({
    go,
    ready,
    announce = true
  }) {
    const g = window.PL.gig,
      all = g.sets.flat(),
      left = all.filter(id => !ready[id]).length;
    const stage = () => {
      window.PL.stageSet = {
        sets: g.sets
      };
      go('stage');
    };
    return /*#__PURE__*/React.createElement("div", null, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      eyebrow: g.eyebrow,
      title: "Next gig",
      trailing: avatar(go)
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16,
        padding: '0 16px 120px'
      }
    }, announce && /*#__PURE__*/React.createElement(Banner, {
      tone: "announcement",
      title: "From Sam"
    }, g.ann), /*#__PURE__*/React.createElement(ReadyCard, {
      title: left + ' songs left to practise',
      sub: "The Wanderers \xB7 you're on drums",
      left: left,
      total: all.length,
      people: [['Sam Mulder', true], ['Lotte Smit', true], ['Bram de Wit', false], ['Ruth Jansen', false]],
      peopleLine: "2 of 4 ready",
      onStage: stage
    }), g.sets.map((set, si) => /*#__PURE__*/React.createElement("div", {
      key: si,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement(SetHeader, {
      set: si + 1,
      count: set.length,
      duration: si ? 'about 20 min' : 'about 25 min'
    }), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false
    }, set.map(songRow(go, ready)))))));
  }
  function LineupScreen({
    go,
    ready
  }) {
    const g = window.PL.gig,
      left = g.sets.flat().filter(id => !ready[id]).length;
    return /*#__PURE__*/React.createElement("div", null, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      eyebrow: "This week",
      title: "Lineup",
      trailing: avatar(go)
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16,
        padding: '0 16px 120px'
      }
    }, /*#__PURE__*/React.createElement(ReadyCard, {
      eyebrow: "Friday 6 November \xB7 20:30 \xB7 Gig",
      title: "The Wanderers at De Kroeg",
      sub: left + " songs left · you're on drums",
      left: left,
      total: g.sets.flat().length,
      onStage: () => {
        window.PL.stageSet = {
          sets: g.sets
        };
        go('stage');
      }
    }), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "Coming up"
    }, window.PL.lineup.map((d, i) => /*#__PURE__*/React.createElement(DateRow, {
      key: i,
      weekday: d.weekday,
      day: d.day,
      title: d.title,
      kind: d.kind,
      subtitle: d.sub,
      group: d.group,
      groupName: d.groupName,
      highlight: i === 0,
      onClick: () => go(d.group === 'church' ? 'church-home' : 'team', d.group)
    })))));
  }
  Object.assign(window, {
    PracticeScreen,
    NextGigScreen,
    LineupScreen,
    PlayWithOthers
  });
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/HomeScreens.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/IPadApp.jsx
try { (() => {
(() => {
  const {
    Icon,
    Avatar
  } = window.PraiseLineupDesignSystem_3c8864;
  function IPadDevice({
    children,
    dark
  }) {
    return /*#__PURE__*/React.createElement("div", {
      style: {
        width: 1194,
        height: 834,
        borderRadius: 46,
        background: '#111',
        padding: 14,
        boxShadow: '0 40px 90px rgba(16,48,28,.28), inset 0 0 0 1.5px #333',
        flexShrink: 0
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        width: '100%',
        height: '100%',
        borderRadius: 33,
        overflow: 'hidden',
        background: 'var(--bg-app)'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        top: 0,
        left: 0,
        right: 0,
        height: 26,
        zIndex: 80,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'space-between',
        padding: '0 24px',
        font: '600 13px/1 -apple-system, var(--font-sans)',
        color: dark ? '#fff' : '#000',
        pointerEvents: 'none'
      }
    }, /*#__PURE__*/React.createElement("span", null, "9:41 \xA0Wed 28 Oct"), /*#__PURE__*/React.createElement("span", {
      style: {
        display: 'flex',
        gap: 6,
        alignItems: 'center'
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "wifi",
      size: 15
    }), /*#__PURE__*/React.createElement(Icon, {
      name: "battery-full",
      size: 22
    }))), children));
  }
  const navFor = M => [['sunday', M.groups.length > 1 ? 'Lineup' : M.tab, M.tabIcon], ['library', 'Library', 'library-big'], ['tools', 'Tools', 'audio-lines']].concat(M.groups.map(g => ['group:' + g, window.PL.GROUPS[g].name, window.PL.GROUPS[g].icon]));
  function IPadApp({
    viewAs = 'Leader',
    announce = true,
    scheduled = true
  }) {
    const st = usePraiseState(viewAs, scheduled);
    const [nav, setNav] = React.useState('sunday');
    const [teamTab, setTeamTab] = React.useState(null);
    const [detail, setDetail] = React.useState({
      screen: 'song',
      id: window.PL.mode().groups.includes('church') && window.PL.mode().groups.length === 1 ? 'well' : 'river'
    });
    const [stage, setStage] = React.useState(false);
    const [focus, setFocus] = React.useState(false);
    const [, force] = React.useState(0);
    const go = (screen, arg) => {
      if (screen === 'song') setDetail({
        screen: 'song',
        id: arg
      });else if (screen === 'merge') setDetail({
        screen: 'merge'
      });else if (screen === 'stage') setStage(true);else if (screen === 'team') {
        const M = window.PL.mode();
        setTeamTab(null);
        setNav(arg === 'band' || arg === 'church' ? 'group:' + arg : M.groups.length === 1 ? 'group:' + M.groups[0] : 'groups');
      } else if (screen === 'church-home') setNav('group:church');else if (screen === 'welcome') setNav('welcome:' + (arg || ''));else setNav(screen);
    };
    const dark = st.theme === 'Dark';
    const left = k => {
      const rest = window.PL.mode().groups.filter(x => x !== k);
      window.PL.setMode(rest.length === 2 ? 'Band + church' : rest[0] === 'band' ? 'Band' : rest[0] === 'church' ? 'Church' : 'Just me');
    };
    const split = nav === 'sunday' || nav === 'library';
    const hideCols = split && focus && detail.screen === 'song';
    const col = {
      width: 372,
      flexShrink: 0,
      height: '100%',
      overflow: 'auto',
      position: 'relative',
      borderRight: '0.5px solid var(--separator)',
      background: 'var(--bg-app)'
    };
    return /*#__PURE__*/React.createElement("div", {
      "data-theme": dark ? 'dark' : undefined,
      style: {
        position: 'relative',
        display: 'flex',
        height: '100%',
        background: 'var(--bg-app)',
        color: 'var(--text-primary)',
        fontFamily: 'var(--font-sans)'
      }
    }, /*#__PURE__*/React.createElement("aside", {
      style: {
        width: 236,
        flexShrink: 0,
        display: hideCols ? 'none' : 'flex',
        flexDirection: 'column',
        gap: 4,
        padding: '44px 12px 18px',
        background: 'var(--surface-sunken)',
        borderRight: '0.5px solid var(--separator)'
      }
    }, /*#__PURE__*/React.createElement("img", {
      className: "jb-lockup-light",
      src: "../../assets/logos/praise-lineup-lockup.svg",
      alt: "Praise Lineup",
      style: {
        width: 160,
        margin: '0 0 18px 6px'
      }
    }), /*#__PURE__*/React.createElement("img", {
      className: "jb-lockup-dark",
      src: "../../assets/logos/praise-lineup-lockup-reversed.svg",
      alt: "Praise Lineup",
      style: {
        width: 160,
        margin: '0 0 18px 6px'
      }
    }), window.PL.mode().groups.length > 0 && null, navFor(window.PL.mode()).map(([id, l, ic]) => {
      const on = nav === id;
      return /*#__PURE__*/React.createElement("button", {
        key: id,
        type: "button",
        onClick: () => {
          setNav(id);
          setTeamTab(null);
        },
        style: {
          height: 44,
          display: 'flex',
          alignItems: 'center',
          gap: 12,
          padding: '0 12px',
          border: 0,
          borderRadius: 12,
          cursor: 'pointer',
          textAlign: 'left',
          background: on ? 'var(--accent)' : 'transparent',
          color: on ? 'var(--text-on-accent)' : 'var(--text-primary)',
          font: (on ? 600 : 500) + ' 16px/1 var(--font-sans)'
        }
      }, /*#__PURE__*/React.createElement(Icon, {
        name: ic,
        size: 20
      }), l, id.startsWith('group:') && /*#__PURE__*/React.createElement("span", {
        style: {
          marginLeft: 'auto',
          minWidth: 20,
          height: 20,
          borderRadius: 10,
          background: on ? 'rgba(255,255,255,.25)' : 'var(--red-500)',
          color: '#fff',
          font: '700 11px/20px var(--font-sans)',
          textAlign: 'center'
        }
      }, "2"));
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }), !window.PL.mode().groups.length && /*#__PURE__*/React.createElement("button", {
      type: "button",
      onClick: () => setNav('groups'),
      style: {
        height: 44,
        display: 'flex',
        alignItems: 'center',
        gap: 12,
        padding: '0 12px',
        border: 0,
        borderRadius: 12,
        cursor: 'pointer',
        background: nav === 'groups' ? 'var(--accent)' : 'transparent',
        color: nav === 'groups' ? 'var(--text-on-accent)' : 'var(--accent)',
        font: '600 16px/1 var(--font-sans)'
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "plus",
      size: 20
    }), "Start or join a group"), /*#__PURE__*/React.createElement("button", {
      type: "button",
      "aria-label": "Settings",
      onClick: () => setNav('settings'),
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 10,
        padding: '10px 10px',
        borderRadius: 14,
        border: 0,
        cursor: 'pointer',
        textAlign: 'left',
        color: 'var(--text-primary)',
        background: nav === 'settings' ? 'var(--accent-soft)' : 'var(--surface-card)'
      }
    }, /*#__PURE__*/React.createElement(Avatar, {
      name: window.PL.mode().me || st.me,
      size: 34
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        minWidth: 0
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        font: '600 14px/18px var(--font-sans)'
      }
    }, window.PL.mode().me || st.me), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-caption)',
        color: 'var(--text-secondary)'
      }
    }, "Settings")), /*#__PURE__*/React.createElement("span", {
      style: {
        marginLeft: 'auto',
        color: 'var(--text-tertiary)'
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "settings",
      size: 18
    })))), split ? /*#__PURE__*/React.createElement(React.Fragment, null, /*#__PURE__*/React.createElement("section", {
      style: {
        ...col,
        display: hideCols ? 'none' : 'block'
      }
    }, nav === 'sunday' ? /*#__PURE__*/React.createElement(HomeFor, {
      go: go,
      st: st,
      announce: announce
    }) : /*#__PURE__*/React.createElement(LibraryScreen, {
      key: detail.id,
      go: go
    })), /*#__PURE__*/React.createElement("main", {
      style: {
        flex: 1,
        minWidth: 0,
        position: 'relative',
        height: '100%',
        background: 'var(--surface-card)'
      }
    }, detail.screen === 'merge' ? /*#__PURE__*/React.createElement(MergeScreen, {
      wide: true,
      back: () => setDetail({
        screen: 'song',
        id: 'well'
      }),
      onSaved: id => {
        setDetail({
          screen: 'song',
          id
        });
        force(x => x + 1);
      }
    }) : /*#__PURE__*/React.createElement(SongScreen, {
      key: detail.id,
      wide: true,
      focus: focus,
      onFocus: () => setFocus(!focus),
      songId: detail.id,
      ready: st.ready,
      setReady: st.setReady
    }))) : /*#__PURE__*/React.createElement("main", {
      style: {
        flex: 1,
        minWidth: 0,
        height: '100%',
        overflow: 'hidden'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        maxWidth: 760,
        height: '100%',
        margin: '0 auto'
      }
    }, nav === 'tools' && /*#__PURE__*/React.createElement(ToolsScreen, null), nav === 'group:church' && /*#__PURE__*/React.createElement(TeamScreen, {
      key: "church",
      schedule: st.schedule,
      setSchedule: st.setSchedule,
      me: st.me,
      leader: st.leader,
      onLeft: left
    }), nav === 'group:band' && /*#__PURE__*/React.createElement(BandScreen, {
      key: "band",
      onLeft: left
    }), nav === 'groups' && /*#__PURE__*/React.createElement(GroupsScreen, {
      go: go,
      open: k => setNav('group:' + k)
    }), nav.startsWith('welcome:') && /*#__PURE__*/React.createElement(WelcomeScreen, {
      key: nav,
      initial: nav.slice(8) || 'choose',
      done: () => setNav('sunday')
    }), nav === 'settings' && /*#__PURE__*/React.createElement(SettingsScreen, {
      back: () => setNav('sunday'),
      theme: st.theme,
      setTheme: st.setTheme,
      go: go
    }))), stage && /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        inset: 0,
        zIndex: 70
      }
    }, /*#__PURE__*/React.createElement(StageScreen, {
      wide: true,
      exit: () => setStage(false)
    })));
  }
  function IPadFit({
    children
  }) {
    const [s, setS] = React.useState(1);
    React.useEffect(() => {
      const f = () => setS(Math.min(1, (window.innerWidth - 300) / 1194, (window.innerHeight - 48) / 834));
      f();
      window.addEventListener('resize', f);
      return () => window.removeEventListener('resize', f);
    }, []);
    return /*#__PURE__*/React.createElement("div", {
      style: {
        width: 1194 * s,
        height: 834 * s,
        flexShrink: 0
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        transform: 'scale(' + s + ')',
        transformOrigin: '0 0'
      }
    }, children));
  }
  Object.assign(window, {
    IPadDevice,
    IPadApp,
    IPadFit
  });
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/IPadApp.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/LibraryScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    IconButton,
    SearchField,
    ListGroup,
    SongRow,
    ListRow,
    Sheet,
    Badge,
    GroupChips,
    GroupTag,
    FreeSongsMeter,
    Icon
  } = window.PraiseLineupDesignSystem_3c8864;
  const KIND = {
    mine: 'Mine',
    band: 'The Wanderers',
    church: 'Riverside',
    starter: 'Songbook'
  };
  function LibraryScreen({
    go
  }) {
    const M = PL.mode();
    const [q, setQ] = React.useState('');
    const [chip, setChip] = React.useState('All');
    const [add, setAdd] = React.useState(false);
    const [to, setTo] = React.useState('Mine');
    const kinds = ['mine'].concat(M.groups).concat(['starter']);
    const all = (PL.custom || []).map(s => ({
      ...s,
      g: 'mine'
    })).concat(PL.bandSongs.map(s => ({
      ...s,
      g: s.group
    }))).concat(PL.songs.map(s => ({
      ...s,
      g: 'church'
    }))).concat(PL.library.filter(s => !PL.songs.some(x => x.id === s.id)).map(s => ({
      ...s,
      g: s.starter ? 'starter' : 'church'
    }))).filter(s => kinds.includes(s.g) || s.g === 'church' && M.solo && false);
    const want = Object.keys(KIND).find(k => KIND[k] === chip);
    const list = all.filter(s => (!want || s.g === want) && (s.title + s.artist + s.key).toLowerCase().includes(q.toLowerCase()));
    const toOpts = ['Mine'].concat(M.groups.map(g => KIND[g]));
    return /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        height: '100%',
        overflow: 'auto'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      title: "Library",
      trailing: /*#__PURE__*/React.createElement(IconButton, {
        icon: "plus",
        label: "Add song",
        variant: "tinted",
        size: 36,
        onClick: () => setAdd(true)
      })
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 12px',
        display: 'flex',
        flexDirection: 'column',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement(SearchField, {
      value: q,
      onChange: setQ,
      placeholder: "Title, artist or key"
    }), /*#__PURE__*/React.createElement(GroupChips, {
      label: "Show",
      options: ['All'].concat(kinds.map(k => KIND[k])),
      value: chip,
      onChange: setChip
    }))), /*#__PURE__*/React.createElement("div", {
      style: {
        paddingBottom: 120
      }
    }, /*#__PURE__*/React.createElement(ListGroup, {
      header: list.length + ' songs'
    }, list.map(s => /*#__PURE__*/React.createElement(SongRow, {
      key: s.g + s.id,
      title: s.title,
      artist: s.artist,
      keyName: s.key,
      time: s.time,
      tempo: s.bpm,
      trailing: /*#__PURE__*/React.createElement("span", {
        style: {
          display: 'flex',
          gap: 4
        }
      }, s.combined && /*#__PURE__*/React.createElement(Badge, {
        tone: "accent",
        icon: "layers"
      }, "Combined"), /*#__PURE__*/React.createElement(GroupTag, {
        kind: s.g
      }, s.g === 'mine' || s.g === 'starter' ? null : KIND[s.g])),
      onClick: () => s.sections && go('song', s.id)
    })))), /*#__PURE__*/React.createElement(Sheet, {
      open: add,
      title: "Add song",
      onClose: () => setAdd(false)
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 8,
        padding: '0 4px 12px'
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 13px/18px var(--font-sans)',
        color: 'var(--text-secondary)'
      }
    }, "Add to"), /*#__PURE__*/React.createElement(GroupChips, {
      label: "Add to",
      options: toOpts,
      value: to,
      onChange: setTo
    })), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false
    }, /*#__PURE__*/React.createElement(ListRow, {
      icon: "clipboard-paste",
      title: /*#__PURE__*/React.createElement("span", {
        style: {
          display: 'inline-flex',
          alignItems: 'center',
          gap: 6
        }
      }, "Paste chords and lyrics", /*#__PURE__*/React.createElement(Badge, {
        tone: "solid"
      }, "New")),
      subtitle: "Chords above the words, from any sheet",
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      icon: "pencil-line",
      iconBg: "var(--linen-500)",
      title: "Type ChordPro",
      subtitle: "With a live preview and the credits",
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      icon: "file-down",
      iconBg: "var(--sky-500)",
      title: "Import song files",
      subtitle: to === 'Riverside' ? 'SongSelect PDFs or ChordPro files' : 'ChordPro files',
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      icon: "layers",
      iconBg: "var(--dawn-500)",
      title: "Combine songs",
      subtitle: "Sections from two songs, in one key",
      accessory: "chevron",
      onClick: () => {
        setAdd(false);
        go('merge');
      }
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '14px 4px 4px'
      }
    }, to === 'Mine' ? /*#__PURE__*/React.createElement(FreeSongsMeter, {
      used: 8
    }) : /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "Group songs never count toward your 30. Adding your own song gives the group its own copy."))));
  }
  window.LibraryScreen = LibraryScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/LibraryScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/MergeScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    Button,
    TextField,
    SegmentedControl,
    ChordChart,
    Badge,
    Icon,
    IconButton,
    Card
  } = window.PraiseLineupDesignSystem_3c8864;
  const chipStyle = {
    height: 32,
    padding: '0 12px 0 8px',
    border: 0,
    borderRadius: 999,
    cursor: 'pointer',
    display: 'flex',
    alignItems: 'center',
    gap: 4,
    background: 'var(--accent-soft)',
    color: 'var(--accent-soft-text)',
    font: '600 13px/1 var(--font-sans)'
  };
  const label = {
    font: '600 13px/18px var(--font-sans)',
    color: 'var(--text-secondary)',
    padding: '0 4px'
  };
  function SongPick({
    title,
    value,
    onChange,
    exclude
  }) {
    return /*#__PURE__*/React.createElement("label", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6,
        flex: 1,
        minWidth: 0
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        fontWeight: 500,
        color: 'var(--text-secondary)'
      }
    }, title), /*#__PURE__*/React.createElement("select", {
      value: value,
      onChange: e => onChange(e.target.value),
      style: {
        height: 44,
        borderRadius: 12,
        border: 0,
        padding: '0 10px',
        background: 'var(--surface-card)',
        boxShadow: 'inset 0 0 0 1px var(--border-subtle)',
        font: 'var(--type-subhead)',
        color: 'var(--text-primary)',
        minWidth: 0
      }
    }, window.PL.songs.filter(s => s.id !== exclude).map(s => /*#__PURE__*/React.createElement("option", {
      key: s.id,
      value: s.id
    }, s.title, " \xB7 ", s.key))));
  }
  function MergeScreen({
    back,
    onSaved,
    wide
  }) {
    const find = id => PL.songs.find(s => s.id === id);
    const [a, setA] = React.useState('grace');
    const [b, setB] = React.useState('well');
    const [arr, setArr] = React.useState([{
      id: 'grace',
      si: 0
    }, {
      id: 'well',
      si: 1
    }, {
      id: 'grace',
      si: 1
    }, {
      id: 'well',
      si: 1
    }]);
    const [key, setKey] = React.useState('G');
    const [name, setName] = React.useState('Amazing Grace with It Is Well chorus');
    const sa = find(a),
      sb = find(b);
    const keys = Array.from(new Set([sa.key, sb.key]));
    const k = keys.includes(key) ? key : sa.key;
    const flats = PL.FLAT_KEYS.includes(k);
    const items = arr.map(it => ({
      ...it,
      song: find(it.id),
      sec: find(it.id).sections[it.si]
    })).filter(x => x.sec && x.sec.lines);
    const move = (i, dd) => {
      const n = arr.slice(),
        j = i + dd;
      if (j < 0 || j >= n.length) return;
      [n[i], n[j]] = [n[j], n[i]];
      setArr(n);
    };
    const moved = [sa, sb].filter(s => s.key !== k && items.some(x => x.id === s.id));
    const save = () => {
      const titles = Array.from(new Set(items.map(x => x.song.title)));
      const song = {
        id: 'mix-' + Date.now(),
        title: name || 'Combined song',
        artist: Array.from(new Set(items.map(x => x.song.artist))).join(' / '),
        key: k,
        time: items[0].song.time,
        bpm: items[0].song.bpm,
        combined: true,
        sections: items.map(x => ({
          label: x.sec.label,
          note: x.sec.note,
          lines: x.sec.lines.map(l => PL.transposeLine(l, PL.ki(k) - PL.ki(x.song.key), flats))
        })),
        credits: ['Combined from ' + titles.join(' and ')].concat(Array.from(new Set(items.flatMap(x => x.song.credits || []))))
      };
      PL.custom.unshift(song);
      onSaved(song.id);
    };
    const editor = /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 18
      }
    }, /*#__PURE__*/React.createElement(TextField, {
      label: "Name",
      value: name,
      onChange: setName
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement(SongPick, {
      title: "First song",
      value: a,
      exclude: b,
      onChange: v => {
        setArr(arr.filter(x => x.id !== a));
        setA(v);
      }
    }), /*#__PURE__*/React.createElement(SongPick, {
      title: "Second song",
      value: b,
      exclude: a,
      onChange: v => {
        setArr(arr.filter(x => x.id !== b));
        setB(v);
      }
    })), /*#__PURE__*/React.createElement(Card, {
      padding: 14,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 14
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "Tap a section to add it to the end"), [sa, sb].map(s => /*#__PURE__*/React.createElement("div", {
      key: s.id,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 8
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 15px/20px var(--font-sans)'
      }
    }, s.title, " ", /*#__PURE__*/React.createElement("span", {
      style: {
        fontWeight: 400,
        color: 'var(--text-tertiary)'
      }
    }, "\xB7 ", s.key, " \xB7 ", s.time)), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexWrap: 'wrap',
        gap: 6
      }
    }, s.sections.map((sec, si) => sec.lines ? /*#__PURE__*/React.createElement("button", {
      key: si,
      type: "button",
      style: chipStyle,
      onClick: () => setArr([...arr, {
        id: s.id,
        si
      }])
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "plus",
      size: 14
    }), sec.label) : null))))), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: label
    }, "Order \xB7 ", items.length, " sections"), /*#__PURE__*/React.createElement("div", {
      style: {
        background: 'var(--surface-card)',
        borderRadius: 20,
        boxShadow: 'var(--shadow-xs)',
        overflow: 'hidden'
      }
    }, items.map((x, i) => /*#__PURE__*/React.createElement("div", {
      key: i,
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 10,
        padding: '8px 10px 8px 14px',
        borderBottom: i < items.length - 1 ? '0.5px solid var(--separator)' : 0
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        width: 22,
        font: '500 14px/1 var(--font-mono)',
        color: 'var(--text-tertiary)'
      }
    }, i + 1), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        minWidth: 0,
        display: 'flex',
        flexDirection: 'column',
        gap: 2
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 6,
        font: 'var(--type-headline)'
      }
    }, x.sec.label, x.song.time !== items[0].song.time && /*#__PURE__*/React.createElement(Badge, {
      tone: "warning"
    }, x.song.time)), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)',
        whiteSpace: 'nowrap',
        overflow: 'hidden',
        textOverflow: 'ellipsis'
      }
    }, x.song.title)), /*#__PURE__*/React.createElement(IconButton, {
      icon: "chevron-up",
      label: "Move up",
      variant: "secondary",
      size: 32,
      disabled: i === 0,
      onClick: () => move(i, -1)
    }), /*#__PURE__*/React.createElement(IconButton, {
      icon: "chevron-down",
      label: "Move down",
      variant: "secondary",
      size: 32,
      disabled: i === items.length - 1,
      onClick: () => move(i, 1)
    }), /*#__PURE__*/React.createElement(IconButton, {
      icon: "x",
      label: "Remove",
      variant: "plain",
      size: 32,
      onClick: () => setArr(arr.filter((_, j) => j !== i))
    }))), !items.length && /*#__PURE__*/React.createElement("div", {
      style: {
        padding: 18,
        font: 'var(--type-subhead)',
        color: 'var(--text-secondary)',
        textAlign: 'center'
      }
    }, "Add sections from either song."))), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 8
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: label
    }, "Play it all in"), /*#__PURE__*/React.createElement(SegmentedControl, {
      options: keys,
      value: k,
      onChange: setKey
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-tertiary)',
        padding: '0 4px'
      }
    }, moved.length ? moved.map(s => s.title + ' moves from ' + s.key + ' to ' + k).join('. ') + '.' : 'Both songs are already in ' + k + '.', " Credits from both songs are kept.")));
    const preview = /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: label
    }, "Preview"), /*#__PURE__*/React.createElement(Card, {
      padding: 18
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-display-s)'
      }
    }, name || 'Combined song'), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)',
        margin: '2px 0 14px'
      }
    }, "Key of ", k, " \xB7 ", items[0] ? items[0].song.time + ' · ' + items[0].song.bpm + ' BPM' : ''), items.map((x, i) => /*#__PURE__*/React.createElement("div", {
      key: i
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-caption)',
        color: 'var(--text-tertiary)',
        marginBottom: 2
      }
    }, "from ", x.song.title), /*#__PURE__*/React.createElement(ChordChart, {
      sections: [{
        label: x.sec.label,
        note: x.sec.note,
        lines: x.sec.lines
      }],
      transpose: PL.ki(k) - PL.ki(x.song.key),
      flats: flats,
      size: 16
    })))));
    return /*#__PURE__*/React.createElement("div", {
      style: {
        height: '100%',
        overflow: 'auto',
        background: 'var(--bg-app)'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: wide ? 28 : 54,
      large: false,
      title: "Combine songs",
      backLabel: "Library",
      onBack: back,
      trailing: /*#__PURE__*/React.createElement(Button, {
        size: "sm",
        onClick: save,
        disabled: !items.length
      }, "Save")
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '8px 16px 60px',
        display: 'grid',
        gridTemplateColumns: wide ? 'minmax(0,1fr) minmax(0,1fr)' : 'minmax(0,1fr)',
        gap: 20,
        alignItems: 'start'
      }
    }, editor, preview));
  }
  window.MergeScreen = MergeScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/MergeScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/ScheduleView.jsx
try { (() => {
(() => {
  const {
    Card,
    Avatar,
    Badge,
    Button,
    Icon,
    Sheet
  } = window.PraiseLineupDesignSystem_3c8864;
  function RoleRow({
    role,
    person,
    me,
    onClick,
    last
  }) {
    const mine = person && person === me;
    return /*#__PURE__*/React.createElement("div", {
      onClick: onClick,
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 12,
        padding: '9px 12px',
        borderRadius: 12,
        background: mine ? 'var(--accent-soft)' : 'transparent',
        cursor: onClick ? 'pointer' : undefined
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        width: 28,
        height: 28,
        borderRadius: 8,
        background: mine ? 'var(--accent)' : 'var(--surface-sunken)',
        color: mine ? 'var(--text-on-accent)' : 'var(--text-secondary)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        flexShrink: 0
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: role.icon,
      size: 15
    })), /*#__PURE__*/React.createElement("span", {
      style: {
        flex: 1,
        font: 'var(--type-subhead)',
        color: 'var(--text-secondary)'
      }
    }, role.id), person ? /*#__PURE__*/React.createElement("span", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 8,
        font: '600 15px/20px var(--font-sans)',
        color: mine ? 'var(--accent-soft-text)' : 'var(--text-primary)'
      }
    }, mine ? 'You' : person.split(' ')[0], /*#__PURE__*/React.createElement(Avatar, {
      name: person,
      size: 24
    })) : /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 14px/20px var(--font-sans)',
        color: 'var(--warning-soft-text)'
      }
    }, "Unassigned"), onClick && /*#__PURE__*/React.createElement(Icon, {
      name: "chevron-down",
      size: 16,
      color: "var(--text-tertiary)"
    }));
  }
  function EditSheet({
    service,
    onClose,
    onSave
  }) {
    const [assign, setAssign] = React.useState(service ? service.assign : {});
    const [open, setOpen] = React.useState(null);
    React.useEffect(() => {
      if (service) {
        setAssign(service.assign);
        setOpen(null);
      }
    }, [service && service.id]);
    const people = PL.people.map(p => p.name).concat(PL.extra);
    return /*#__PURE__*/React.createElement(Sheet, {
      open: !!service,
      detent: "large",
      title: service ? service.long : '',
      onClose: onClose,
      footer: /*#__PURE__*/React.createElement("div", {
        style: {
          display: 'flex',
          flexDirection: 'column',
          gap: 8
        }
      }, /*#__PURE__*/React.createElement(Button, {
        full: true,
        onClick: () => onSave(assign)
      }, "Save and notify team"), /*#__PURE__*/React.createElement("span", {
        style: {
          font: 'var(--type-caption)',
          color: 'var(--text-tertiary)',
          textAlign: 'center'
        }
      }, "Changes show in each member's calendar the next time their app syncs."))
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 2
      }
    }, PL.roles.map(r => /*#__PURE__*/React.createElement("div", {
      key: r.id
    }, /*#__PURE__*/React.createElement(RoleRow, {
      role: r,
      person: assign[r.id],
      onClick: () => setOpen(open === r.id ? null : r.id)
    }), open === r.id && /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexWrap: 'wrap',
        gap: 6,
        padding: '6px 12px 12px 52px'
      }
    }, people.concat([null]).map(p => {
      const on = assign[r.id] === p;
      return /*#__PURE__*/React.createElement("button", {
        key: p || 'none',
        type: "button",
        onClick: () => {
          setAssign({
            ...assign,
            [r.id]: p
          });
          setOpen(null);
        },
        style: {
          height: 32,
          padding: p ? '0 12px 0 4px' : '0 12px',
          border: 0,
          borderRadius: 999,
          cursor: 'pointer',
          display: 'flex',
          alignItems: 'center',
          gap: 6,
          font: '600 13px/1 var(--font-sans)',
          background: on ? 'var(--accent)' : 'var(--surface-sunken)',
          color: on ? 'var(--text-on-accent)' : 'var(--text-primary)'
        }
      }, p && /*#__PURE__*/React.createElement(Avatar, {
        name: p,
        size: 24
      }), p ? p.split(' ')[0] : 'Unassigned');
    }))))));
  }
  function ScheduleView({
    schedule,
    setSchedule,
    me,
    leader
  }) {
    const [editing, setEditing] = React.useState(null);
    const mineCount = schedule.filter(s => Object.values(s.assign).includes(me)).length;
    return /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 12
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 8,
        padding: '0 4px'
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        flex: 1,
        font: '600 13px/18px var(--font-sans)',
        color: 'var(--text-secondary)'
      }
    }, "November \xB7 you serve ", mineCount, " of ", schedule.length), leader && /*#__PURE__*/React.createElement(Button, {
      size: "sm",
      variant: "tinted",
      icon: "plus"
    }, "Add service")), schedule.map(s => {
      const mine = Object.entries(s.assign).filter(([, p]) => p === me).map(([r]) => r);
      const gaps = PL.roles.filter(r => !s.assign[r.id]).length;
      return /*#__PURE__*/React.createElement(Card, {
        key: s.id,
        padding: 14,
        style: {
          display: 'flex',
          flexDirection: 'column',
          gap: 8,
          boxShadow: mine.length ? 'inset 0 0 0 1.5px var(--accent), var(--shadow-card)' : undefined
        }
      }, /*#__PURE__*/React.createElement("div", {
        style: {
          display: 'flex',
          alignItems: 'flex-start',
          gap: 10,
          padding: '2px 4px 4px'
        }
      }, /*#__PURE__*/React.createElement("div", {
        style: {
          flex: 1
        }
      }, /*#__PURE__*/React.createElement("div", {
        style: {
          font: 'var(--type-display-s)',
          color: 'var(--text-primary)'
        }
      }, s.date), /*#__PURE__*/React.createElement("div", {
        style: {
          display: 'flex',
          flexWrap: 'wrap',
          gap: 6,
          marginTop: 6
        }
      }, /*#__PURE__*/React.createElement(Badge, {
        icon: "clock"
      }, s.time), s.lineup === 'Published' && /*#__PURE__*/React.createElement(Badge, {
        tone: "accent",
        icon: "list-music"
      }, "Lineup published"), s.lineup === 'Draft' && /*#__PURE__*/React.createElement(Badge, {
        tone: "warning"
      }, "Lineup draft"), !s.lineup && /*#__PURE__*/React.createElement(Badge, null, "No lineup yet"), gaps > 0 && /*#__PURE__*/React.createElement(Badge, {
        tone: "warning",
        icon: "user-round-x"
      }, gaps, " open"))), leader ? /*#__PURE__*/React.createElement(Button, {
        size: "sm",
        variant: "secondary",
        icon: "pencil",
        onClick: () => setEditing(s)
      }, "Edit") : mine.length ? /*#__PURE__*/React.createElement(Badge, {
        tone: "solid",
        icon: "check"
      }, "You're on") : null), /*#__PURE__*/React.createElement("div", {
        style: {
          display: 'flex',
          flexDirection: 'column'
        }
      }, PL.roles.map(r => /*#__PURE__*/React.createElement(RoleRow, {
        key: r.id,
        role: r,
        person: s.assign[r.id],
        me: me
      }))), !leader && mine.length > 0 && /*#__PURE__*/React.createElement(Button, {
        size: "sm",
        variant: "plain",
        style: {
          alignSelf: 'center'
        }
      }, "Can't make it? Tell Anna"));
    }), /*#__PURE__*/React.createElement(EditSheet, {
      service: editing,
      onClose: () => setEditing(null),
      onSave: a => {
        setSchedule(schedule.map(x => x.id === editing.id ? {
          ...x,
          assign: a
        } : x));
        setEditing(null);
      }
    }));
  }
  window.ScheduleView = ScheduleView;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/ScheduleView.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/SettingsScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    ListGroup,
    ListRow,
    Switch,
    SegmentedControl,
    PlusSheet
  } = window.PraiseLineupDesignSystem_3c8864;
  function SettingsScreen({
    back,
    theme,
    setTheme,
    go
  }) {
    const [plusOpen, setPlusOpen] = React.useState(false);
    const [cal, setCal] = React.useState(true);
    const M = window.PL.mode();
    return /*#__PURE__*/React.createElement("div", {
      style: {
        height: '100%',
        overflow: 'auto'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      title: "Settings",
      backLabel: M.tab,
      onBack: back
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 22,
        paddingBottom: 60
      }
    }, M.solo ? /*#__PURE__*/React.createElement(ListGroup, {
      footer: "Just me works without an account. Sign in to join a group or buy Plus."
    }, /*#__PURE__*/React.createElement(ListRow, {
      icon: "user",
      iconBg: "var(--linen-500)",
      title: "Not signed in",
      subtitle: "Sign in with Apple",
      accessory: "chevron"
    })) : /*#__PURE__*/React.createElement(ListGroup, null, /*#__PURE__*/React.createElement(ListRow, {
      title: M.me || 'Anna Visser',
      subtitle: M.groups.map(g => window.PL.GROUPS[g].name).join(' · '),
      accessory: "chevron"
    })), /*#__PURE__*/React.createElement(ListGroup, {
      header: "Plus",
      footer: "One purchase of $14.99. No subscriptions."
    }, /*#__PURE__*/React.createElement(ListRow, {
      icon: "sparkles",
      iconBg: "var(--shout-500)",
      title: "Praise Lineup Plus",
      detail: "8 of 30 songs",
      accessory: "chevron",
      onClick: () => setPlusOpen(true)
    })), /*#__PURE__*/React.createElement(ListGroup, {
      header: "Groups",
      footer: "Add a band or church team any time. Joining is always free."
    }, M.groups.map(g => /*#__PURE__*/React.createElement(ListRow, {
      key: g,
      icon: window.PL.GROUPS[g].icon,
      iconBg: g === 'band' ? 'var(--dawn-500)' : 'var(--green-600)',
      title: window.PL.GROUPS[g].name,
      subtitle: window.PL.GROUPS[g].sub,
      accessory: "chevron"
    })), /*#__PURE__*/React.createElement(ListRow, {
      icon: "plus",
      iconBg: "var(--linen-500)",
      title: "Start or join a group",
      accessory: "chevron"
    })), /*#__PURE__*/React.createElement(ListGroup, {
      header: "My part",
      footer: "Sets what song screens and stage mode show you. Drums: tempo first, lyrics only. Vocals: lyrics only, bigger text."
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '12px 16px'
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      size: "sm",
      options: ['Chords', 'Drums', 'Vocals'],
      value: plPart(),
      onChange: v => window.PL.setPart && window.PL.setPart(v)
    }))), /*#__PURE__*/React.createElement(ListGroup, {
      header: "Appearance",
      footer: "Stage mode stays dark unless you choose light."
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '12px 16px'
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      size: "sm",
      options: ['Automatic', 'Light', 'Dark'],
      value: theme,
      onChange: setTheme
    })), /*#__PURE__*/React.createElement(ListRow, {
      icon: "presentation",
      iconBg: "var(--night-600)",
      title: "Stage mode",
      detail: "Dark",
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      icon: "type",
      title: "Smallest text size",
      detail: "14 pt",
      accessory: "chevron"
    })), /*#__PURE__*/React.createElement(ListGroup, {
      header: M.settingsHead
    }, /*#__PURE__*/React.createElement(ListRow, {
      icon: "moon-star",
      iconBg: "var(--sky-500)",
      title: "Stage Focus setup",
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      icon: "calendar",
      iconBg: "var(--dawn-500)",
      title: 'Add my ' + M.events + ' to Calendar',
      accessory: /*#__PURE__*/React.createElement(Switch, {
        checked: cal,
        onChange: setCal
      })
    }), /*#__PURE__*/React.createElement(ListRow, {
      icon: "bell",
      iconBg: "var(--red-500)",
      title: "Notifications",
      accessory: "chevron"
    })), /*#__PURE__*/React.createElement(ListGroup, {
      header: M.solo ? 'Account' : M.id
    }, !M.solo && /*#__PURE__*/React.createElement(ListRow, {
      title: 'Hand the ' + M.groupWord + ' to another member',
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      title: "Contact and privacy",
      accessory: "chevron"
    }), /*#__PURE__*/React.createElement(ListRow, {
      title: "Delete my account",
      destructive: true
    }))), /*#__PURE__*/React.createElement(PlusSheet, {
      open: plusOpen,
      onClose: () => setPlusOpen(false)
    }));
  }
  window.SettingsScreen = SettingsScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/SettingsScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/SongScreen.jsx
try { (() => {
function _extends() { return _extends = Object.assign ? Object.assign.bind() : function (n) { for (var e = 1; e < arguments.length; e++) { var t = arguments[e]; for (var r in t) ({}).hasOwnProperty.call(t, r) && (n[r] = t[r]); } return n; }, _extends.apply(null, arguments); }
(() => {
  const {
    NavBar,
    IconButton,
    Badge,
    ChordChart,
    ChordDiagram,
    KeyPicker,
    MetronomeBar,
    TempoPanel,
    ReadyCheck,
    Sheet,
    Stepper,
    Switch,
    SegmentedControl,
    ListGroup,
    ListRow,
    Card,
    Icon
  } = window.PraiseLineupDesignSystem_3c8864;
  function DockButton({
    label,
    value,
    icon,
    active,
    onClick
  }) {
    return /*#__PURE__*/React.createElement("button", {
      type: "button",
      onClick: onClick,
      style: {
        flex: 1,
        height: 50,
        border: 0,
        borderRadius: 999,
        cursor: 'pointer',
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 2,
        background: active ? 'var(--accent)' : 'transparent',
        color: active ? 'var(--text-on-accent)' : 'var(--text-primary)'
      }
    }, icon ? /*#__PURE__*/React.createElement(Icon, {
      name: icon,
      size: 21
    }) : /*#__PURE__*/React.createElement("span", {
      style: {
        font: '700 17px/1 var(--font-sans)',
        color: active ? 'inherit' : 'var(--chord)'
      }
    }, value), /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 10px/1 var(--font-sans)',
        opacity: 0.85
      }
    }, label));
  }
  function SongScreen({
    songId,
    back,
    ready,
    setReady,
    wide,
    focus,
    onFocus
  }) {
    const part = plPart();
    const [cur, setCur] = React.useState(songId);
    const song = PL.findSong(cur) || PL.songs[4];
    const li = PL.songs.indexOf(song);
    const [key, setKey] = React.useState(song.key);
    const [capo, setCapo] = React.useState(0);
    const [sheet, setSheet] = React.useState(null);
    const [chord, setChord] = React.useState(null);
    const [lyricsOnly, setLyricsOnly] = React.useState(part !== 'Chords');
    const [notes, setNotes] = React.useState(true);
    const [size, setSize] = React.useState(wide ? 20 : 18);
    const [cols, setCols] = React.useState('Auto');
    const [playing, setPlaying] = React.useState(false);
    const [bpm, setBpm] = React.useState(song.bpm);
    const [beat, setBeat] = React.useState(-1);
    const [autoScroll, setAutoScroll] = React.useState(true);
    const scroller = React.useRef(null);
    const beats = parseInt(song.time, 10);
    const tap = useTap(setBpm);
    React.useEffect(() => {
      setKey(song.key);
      setBpm(song.bpm);
      if (scroller.current) scroller.current.scrollTop = 0;
    }, [cur]);
    React.useEffect(() => {
      if (!playing) {
        setBeat(-1);
        return;
      }
      let b = -1;
      const id = setInterval(() => {
        b = (b + 1) % beats;
        setBeat(b);
        if (autoScroll && scroller.current) scroller.current.scrollTop += 6;
      }, 60000 / bpm);
      return () => clearInterval(id);
    }, [playing, bpm, autoScroll, beats]);
    const transpose = PL.ki(key) - PL.ki(song.key);
    const shapeKey = PL.shift(key, -capo);
    const flats = PL.FLAT_KEYS.includes(capo ? shapeKey : key);
    const notTeam = key !== song.key;
    const diagram = chord && PL.chords[chord.replace('♯', '#')];
    const close = () => setSheet(null);
    return /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        height: '100%',
        display: 'flex',
        flexDirection: 'column',
        background: 'var(--surface-card)'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: wide ? 28 : 54,
      large: false,
      title: "",
      backLabel: back ? "Back" : undefined,
      onBack: back,
      leading: onFocus ? /*#__PURE__*/React.createElement(IconButton, {
        icon: focus ? "minimize-2" : "maximize-2",
        label: focus ? "Show lineup" : "Full screen chart",
        variant: "secondary",
        size: 34,
        onClick: onFocus
      }) : null,
      trailing: /*#__PURE__*/React.createElement(IconButton, {
        icon: "ellipsis",
        label: "More",
        variant: "secondary",
        size: 34
      })
    }), /*#__PURE__*/React.createElement("div", {
      ref: scroller,
      style: {
        flex: 1,
        overflow: 'auto',
        padding: part === 'Drums' ? wide ? '4px 32px 400px' : '4px 20px 400px' : wide ? '4px 32px 200px' : '4px 20px 220px',
        scrollBehavior: 'smooth'
      }
    }, /*#__PURE__*/React.createElement("h1", {
      style: {
        margin: 0,
        font: 'var(--type-display-m)',
        letterSpacing: '-.01em'
      }
    }, song.title), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-subhead)',
        color: 'var(--text-secondary)',
        margin: '4px 0 10px'
      }
    }, song.artist, " \xB7 ", song.time, " \xB7 ", song.bpm, " BPM"), part === 'Drums' && song.stageNote && /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'italic 500 14px/1.35 var(--font-sans)',
        color: 'var(--note)',
        background: 'var(--note-bg)',
        padding: '8px 12px',
        borderRadius: 12,
        marginBottom: 12
      }
    }, song.stageNote), (capo > 0 || notTeam || lyricsOnly) && /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexWrap: 'wrap',
        gap: 6,
        marginBottom: 12
      }
    }, notTeam && /*#__PURE__*/React.createElement("button", {
      onClick: () => setKey(song.key),
      style: {
        border: 0,
        background: 'none',
        padding: 0,
        cursor: 'pointer'
      }
    }, /*#__PURE__*/React.createElement(Badge, {
      tone: "warning",
      icon: "undo-2"
    }, "Not the team key \xB7 back to ", song.key)), capo > 0 && /*#__PURE__*/React.createElement(Badge, {
      tone: "accent"
    }, "Capo ", capo, ": play ", shapeKey, " shapes, sounds in ", key), lyricsOnly && /*#__PURE__*/React.createElement(Badge, null, "Lyrics only")), /*#__PURE__*/React.createElement("div", {
      style: {
        height: 6
      }
    }), /*#__PURE__*/React.createElement(ChordChart, {
      sections: song.sections,
      transpose: transpose,
      capo: capo,
      flats: flats,
      lyricsOnly: lyricsOnly,
      showNotes: notes,
      size: size,
      columns: cols === '2' || cols === 'Auto' && wide && focus ? 2 : 1,
      onChordTap: c => {
        setChord(c);
        setSheet('chord');
      },
      credits: song.credits
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        justifyContent: 'center',
        padding: '20px 0 0'
      }
    }, /*#__PURE__*/React.createElement(ReadyCheck, {
      size: "lg",
      ready: !!ready[song.id],
      onToggle: v => setReady(song.id, v)
    }))), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        left: wide ? 'calc(50% - 250px)' : 12,
        right: wide ? 'calc(50% - 250px)' : 12,
        bottom: wide ? 22 : 26,
        display: 'flex',
        flexDirection: 'column',
        gap: 8,
        zIndex: 5
      }
    }, part === 'Drums' ? /*#__PURE__*/React.createElement(TempoPanel, {
      feel: song.feel,
      bpm: bpm,
      teamBpm: song.bpm,
      time: song.time,
      subdivision: song.sub,
      countIn: song.countIn,
      playing: playing,
      beat: beat,
      onToggle: () => setPlaying(!playing),
      onTempo: setBpm,
      onTap: tap,
      onSaveTeam: PL.leader ? () => {} : undefined,
      onPrev: li > 0 ? () => setCur(PL.songs[li - 1].id) : li === 0 ? null : undefined,
      onNext: li >= 0 && li < PL.songs.length - 1 ? () => setCur(PL.songs[li + 1].id) : li >= 0 ? null : undefined,
      nextLabel: li >= 0 && PL.songs[li + 1] ? PL.songs[li + 1].title + ' · ' + PL.songs[li + 1].bpm + ' · ' + PL.songs[li + 1].time : undefined,
      accessory: /*#__PURE__*/React.createElement("div", {
        style: {
          display: 'flex',
          gap: 6
        }
      }, /*#__PURE__*/React.createElement(IconButton, {
        icon: "music-2",
        label: "Show chords",
        variant: "secondary",
        size: 34,
        active: !lyricsOnly,
        onClick: () => setLyricsOnly(!lyricsOnly)
      }), /*#__PURE__*/React.createElement(IconButton, {
        icon: "type",
        label: "Display",
        variant: "secondary",
        size: 34,
        onClick: () => setSheet('display')
      })),
      style: {
        background: 'var(--surface-glass)',
        backdropFilter: 'var(--blur-glass)',
        WebkitBackdropFilter: 'var(--blur-glass)'
      }
    }) : /*#__PURE__*/React.createElement(React.Fragment, null, playing && /*#__PURE__*/React.createElement(MetronomeBar, {
      bpm: bpm,
      teamBpm: song.bpm,
      time: song.time,
      playing: true,
      beat: beat,
      onToggle: () => setPlaying(false),
      onTempo: setBpm,
      onTap: () => {},
      autoScroll: autoScroll,
      onAutoScroll: () => setAutoScroll(!autoScroll)
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        gap: 2,
        padding: 5,
        borderRadius: 999,
        background: 'var(--surface-glass)',
        backdropFilter: 'var(--blur-glass)',
        WebkitBackdropFilter: 'var(--blur-glass)',
        boxShadow: 'var(--shadow-raised), inset 0 0 0 .5px var(--border-subtle)'
      }
    }, /*#__PURE__*/React.createElement(DockButton, {
      label: "Key",
      value: key,
      onClick: () => setSheet('key')
    }), part === 'Chords' && /*#__PURE__*/React.createElement(DockButton, {
      label: "Capo",
      value: capo || '–',
      onClick: () => setSheet('capo')
    }), /*#__PURE__*/React.createElement(DockButton, {
      label: "Click",
      icon: "metronome",
      active: playing,
      onClick: () => setPlaying(!playing)
    }), part === 'Chords' ? /*#__PURE__*/React.createElement(DockButton, {
      label: "Lyrics",
      icon: "mic-vocal",
      active: lyricsOnly,
      onClick: () => setLyricsOnly(!lyricsOnly)
    }) : /*#__PURE__*/React.createElement(DockButton, {
      label: "Chords",
      icon: "music-2",
      active: !lyricsOnly,
      onClick: () => setLyricsOnly(!lyricsOnly)
    }), /*#__PURE__*/React.createElement(DockButton, {
      label: "Display",
      icon: "type",
      onClick: () => setSheet('display')
    })))), /*#__PURE__*/React.createElement(Sheet, {
      open: sheet === 'key',
      title: "Key",
      onClose: close
    }, /*#__PURE__*/React.createElement(KeyPicker, {
      value: key,
      original: song.key,
      onChange: setKey
    }), /*#__PURE__*/React.createElement("p", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)',
        margin: '14px 4px 0'
      }
    }, "Just for you. The team still plays in ", song.key, ".")), /*#__PURE__*/React.createElement(Sheet, {
      open: sheet === 'capo',
      title: "Capo",
      onClose: close
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        gap: 16,
        padding: '8px 0 4px'
      }
    }, /*#__PURE__*/React.createElement(Stepper, {
      size: 44,
      value: capo,
      caption: "fret",
      min: 0,
      max: 11,
      onDecrement: () => setCapo(Math.max(0, capo - 1)),
      onIncrement: () => setCapo(Math.min(11, capo + 1))
    }), /*#__PURE__*/React.createElement(Card, {
      variant: "tint",
      style: {
        width: '100%',
        textAlign: 'center',
        font: 'var(--type-callout)',
        color: 'var(--accent-soft-text)'
      }
    }, capo ? 'Capo ' + capo + ': play ' + shapeKey + ' shapes, sounds in ' + key : 'No capo. Chords show as they sound.'))), /*#__PURE__*/React.createElement(Sheet, {
      open: sheet === 'display',
      title: "Display",
      onClose: close
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement(IconButton, {
      icon: "a-arrow-down",
      label: "Smaller text",
      variant: "secondary",
      onClick: () => setSize(Math.max(14, size - 2))
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        textAlign: 'center',
        font: 'var(--type-headline)'
      }
    }, size, " pt"), /*#__PURE__*/React.createElement(IconButton, {
      icon: "a-arrow-up",
      label: "Bigger text",
      variant: "secondary",
      onClick: () => setSize(Math.min(30, size + 2))
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "Columns"), /*#__PURE__*/React.createElement(SegmentedControl, {
      options: ['Auto', '1', '2'],
      value: cols,
      onChange: setCols
    })), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false
    }, /*#__PURE__*/React.createElement(ListRow, {
      title: "Fit to screen",
      accessory: /*#__PURE__*/React.createElement(Switch, {
        checked: true
      })
    }), /*#__PURE__*/React.createElement(ListRow, {
      title: "Lyrics only",
      accessory: /*#__PURE__*/React.createElement(Switch, {
        checked: lyricsOnly,
        onChange: setLyricsOnly
      })
    }), /*#__PURE__*/React.createElement(ListRow, {
      title: "Show notes",
      accessory: /*#__PURE__*/React.createElement(Switch, {
        checked: notes,
        onChange: setNotes
      })
    })))), /*#__PURE__*/React.createElement(Sheet, {
      open: sheet === 'chord',
      title: chord ? chord + (capo ? ' shape' : '') : '',
      onClose: close
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        gap: 10,
        padding: '0 0 8px'
      }
    }, diagram ? /*#__PURE__*/React.createElement(ChordDiagram, _extends({
      name: chord
    }, diagram, {
      width: 170,
      showName: false
    })) : /*#__PURE__*/React.createElement("div", {
      style: {
        padding: 30,
        color: 'var(--text-secondary)'
      }
    }, "No diagram for ", chord, " yet."), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        width: 18,
        height: 6,
        borderRadius: 3,
        background: 'var(--accent)'
      }
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        width: 6,
        height: 6,
        borderRadius: 3,
        background: 'var(--border-strong)'
      }
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        width: 6,
        height: 6,
        borderRadius: 3,
        background: 'var(--border-strong)'
      }
    })), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "Swipe for other fingerings"))));
  }
  window.SongScreen = SongScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/SongScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/StageScreen.jsx
try { (() => {
(() => {
  const {
    ChordChart,
    Icon,
    TempoPanel,
    SetHeader
  } = window.PraiseLineupDesignSystem_3c8864;
  function StageScreen({
    exit,
    wide
  }) {
    const songs = window.PL.stageSongs();
    const part = plPart();
    const drums = part === 'Drums';
    const [i, setI] = React.useState(0);
    const [hold, setHold] = React.useState(0);
    const [click, setClick] = React.useState(false);
    const [adjust, setAdjust] = React.useState(false);
    const [tempos, setTempos] = React.useState({});
    const s = songs[i],
      next = songs[i + 1];
    const bpm = tempos[s.id] || s.bpm;
    const beat = useClick(bpm, s.time, click);
    const tap = useTap(v => setTempos(t => ({
      ...t,
      [s.id]: v
    })));
    const go = j => setI(Math.max(0, Math.min(songs.length - 1, j)));
    const timer = React.useRef(null);
    const startHold = () => {
      const t0 = Date.now();
      timer.current = setInterval(() => {
        const p = Math.min(1, (Date.now() - t0) / 900);
        setHold(p);
        if (p >= 1) {
          clearInterval(timer.current);
          exit();
        }
      }, 30);
    };
    const endHold = () => {
      clearInterval(timer.current);
      setHold(0);
    };
    return /*#__PURE__*/React.createElement("div", {
      "data-theme": "dark",
      style: {
        position: 'relative',
        height: '100%',
        background: 'var(--bg-app)',
        color: 'var(--text-primary)',
        display: 'flex',
        flexDirection: 'column'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: (wide ? 30 : 58) + 'px ' + (wide ? 28 : 16) + 'px 10px',
        display: 'flex',
        alignItems: 'center',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement("button", {
      onPointerDown: startHold,
      onPointerUp: endHold,
      onPointerLeave: endHold,
      "aria-label": "Hold to exit",
      style: {
        position: 'relative',
        height: 36,
        padding: '0 14px',
        borderRadius: 999,
        border: 0,
        background: 'var(--surface-raised)',
        color: 'var(--text-secondary)',
        font: '600 13px/1 var(--font-sans)',
        cursor: 'pointer',
        overflow: 'hidden'
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        position: 'absolute',
        inset: 0,
        width: hold * 100 + '%',
        background: 'var(--accent-soft)'
      }
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        position: 'relative'
      }
    }, "Hold to exit")), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 13px/1 var(--font-sans)',
        color: 'var(--text-secondary)',
        display: 'flex',
        alignItems: 'center',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "cloud-off",
      size: 14
    }), "Offline ready")), /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '4px ' + (wide ? 32 : 20) + 'px 12px',
        display: 'flex',
        alignItems: 'flex-end',
        gap: 12
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        minWidth: 0
      }
    }, s.setNo ? /*#__PURE__*/React.createElement(SetHeader, {
      stage: true,
      set: s.setNo,
      song: s.setIdx,
      of: s.setLen
    }) : /*#__PURE__*/React.createElement(SetHeader, {
      stage: true,
      song: i + 1,
      of: songs.length
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        font: '500 ' + (wide ? 36 : 30) + 'px/1.1 var(--font-display)',
        marginTop: 6
      }
    }, s.title)), /*#__PURE__*/React.createElement("div", {
      style: {
        textAlign: 'right',
        font: '700 28px/1 var(--font-sans)',
        color: drums ? 'var(--text-primary)' : 'var(--chord)'
      }
    }, drums ? bpm : s.key, /*#__PURE__*/React.createElement("div", {
      style: {
        font: '500 12px/1.6 var(--font-sans)',
        color: 'var(--text-secondary)'
      }
    }, drums ? s.time + ' · key ' + s.key : s.time + ' · ' + s.bpm))), s.stageNote && /*#__PURE__*/React.createElement("div", {
      style: {
        margin: '0 ' + (wide ? 32 : 20) + 'px 8px',
        padding: '10px 14px',
        borderRadius: 14,
        background: 'var(--note-bg)',
        display: 'flex',
        gap: 10,
        alignItems: 'flex-start'
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        color: 'var(--note)',
        paddingTop: 1
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "sticky-note",
      size: 18
    })), /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 ' + (wide ? 18 : 16) + 'px/1.35 var(--font-sans)',
        color: 'var(--note)'
      }
    }, s.stageNote)), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        minHeight: 0,
        display: 'flex',
        flexDirection: wide ? 'row' : 'column',
        gap: wide ? 24 : 10,
        padding: drums && wide ? '0 32px' : 0
      }
    }, drums && /*#__PURE__*/React.createElement("div", {
      style: {
        width: wide ? 380 : 'auto',
        flexShrink: 0,
        padding: wide ? '8px 0 0' : '0 16px'
      }
    }, /*#__PURE__*/React.createElement(TempoPanel, {
      size: wide ? 'lg' : 'md',
      feel: s.feel,
      bpm: bpm,
      teamBpm: s.bpm,
      time: s.time,
      subdivision: s.sub,
      countIn: s.countIn,
      playing: click,
      beat: beat,
      locked: !adjust,
      onToggle: () => setClick(!click),
      onTempo: v => setTempos(t => ({
        ...t,
        [s.id]: v
      })),
      onTap: tap,
      onPrev: i > 0 ? () => go(i - 1) : null,
      onNext: next ? () => go(i + 1) : null,
      nextLabel: next ? next.title + ' · ' + next.bpm + ' · ' + next.time : 'Last song',
      accessory: /*#__PURE__*/React.createElement("button", {
        type: "button",
        onClick: () => setAdjust(!adjust),
        style: {
          height: 30,
          padding: '0 12px',
          borderRadius: 999,
          border: 0,
          cursor: 'pointer',
          background: adjust ? 'var(--warning-soft)' : 'var(--surface-sunken)',
          color: adjust ? 'var(--warning-soft-text)' : 'var(--text-secondary)',
          font: '600 12px/1 var(--font-sans)',
          display: 'flex',
          alignItems: 'center',
          gap: 5
        }
      }, /*#__PURE__*/React.createElement(Icon, {
        name: adjust ? 'lock-open' : 'lock',
        size: 13
      }), adjust ? 'Done' : 'Adjust')
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        flex: 1,
        minHeight: 0,
        overflow: 'hidden',
        padding: '8px ' + (drums && wide ? 0 : wide ? 32 : 20) + 'px 0'
      }
    }, /*#__PURE__*/React.createElement(ChordChart, {
      sections: s.sections,
      size: drums ? wide ? 18 : 16 : part === 'Vocals' ? wide ? 28 : 25 : wide ? 24 : 22,
      columns: wide && !drums ? 2 : 1,
      lyricsOnly: part !== 'Chords',
      showNotes: true
    }), /*#__PURE__*/React.createElement("div", {
      onClick: () => go(i - 1),
      style: {
        position: 'absolute',
        left: 0,
        top: 0,
        bottom: 0,
        width: '30%',
        cursor: 'w-resize'
      }
    }), /*#__PURE__*/React.createElement("div", {
      onClick: () => go(i + 1),
      style: {
        position: 'absolute',
        right: 0,
        top: 0,
        bottom: 0,
        width: '70%',
        cursor: 'e-resize'
      }
    }))), !drums && /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '14px ' + (wide ? 32 : 20) + 'px ' + (wide ? 22 : 34) + 'px',
        display: 'flex',
        alignItems: 'center',
        gap: 12,
        borderTop: '0.5px solid var(--separator)'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        gap: 6
      }
    }, songs.map((x, k) => /*#__PURE__*/React.createElement("span", {
      key: x.id,
      style: {
        marginLeft: k && x.setNo && songs[k - 1].setNo !== x.setNo ? 8 : 0,
        width: k === i ? 20 : 7,
        height: 7,
        borderRadius: 4,
        background: k === i ? 'var(--accent)' : 'var(--border-strong)'
      }
    }))), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        textAlign: 'right'
      }
    }, next ? /*#__PURE__*/React.createElement(React.Fragment, null, /*#__PURE__*/React.createElement("div", {
      style: {
        font: '600 11px/1 var(--font-sans)',
        letterSpacing: '.08em',
        textTransform: 'uppercase',
        color: next.setNo && next.setNo !== s.setNo ? 'var(--live)' : 'var(--text-tertiary)'
      }
    }, next.setNo && next.setNo !== s.setNo ? 'After the break · Set ' + next.setNo : 'Next'), /*#__PURE__*/React.createElement("div", {
      style: {
        font: '600 16px/1.4 var(--font-sans)'
      }
    }, next.title, " \xB7 ", /*#__PURE__*/React.createElement("span", {
      style: {
        color: 'var(--chord)'
      }
    }, next.key))) : /*#__PURE__*/React.createElement("div", {
      style: {
        font: '600 15px/1.3 var(--font-sans)',
        color: 'var(--text-secondary)'
      }
    }, s.setNo ? 'Last song of the last set' : 'Last song'))), drums && !wide && /*#__PURE__*/React.createElement("div", {
      style: {
        height: 30
      }
    }));
  }
  window.StageScreen = StageScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/StageScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/SundayScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    Avatar,
    Banner,
    Card,
    Button,
    ListGroup,
    SongRow,
    ProgressRing,
    Badge,
    Icon
  } = window.PraiseLineupDesignSystem_3c8864;
  function SundayScreen({
    go,
    ready,
    offline,
    announce,
    myRoles,
    nextMine,
    leader,
    me,
    back
  }) {
    const songs = window.PL.songs;
    const mine = songs.filter(s => ready[s.id]).length;
    const teamReady = [true, true, false, true, false];
    const M = window.PL.MODES.Church;
    return /*#__PURE__*/React.createElement("div", null, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      eyebrow: window.PL.MODES.Church.eyebrow,
      title: "This Sunday",
      backLabel: back ? "Lineup" : undefined,
      onBack: back,
      trailing: /*#__PURE__*/React.createElement("button", {
        onClick: () => go('settings'),
        style: {
          border: 0,
          background: 'none',
          padding: 0,
          cursor: 'pointer'
        }
      }, /*#__PURE__*/React.createElement(Avatar, {
        name: me,
        size: 34
      }))
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16,
        padding: '0 16px 120px'
      }
    }, offline && /*#__PURE__*/React.createElement(Banner, {
      tone: "offline",
      title: "Offline"
    }, "Showing the lineup saved on this iPhone."), M.solo ? null : announce ? /*#__PURE__*/React.createElement(Banner, {
      tone: "announcement",
      title: "From Anna"
    }, M.ann) : myRoles.length ? /*#__PURE__*/React.createElement(Banner, {
      tone: "scheduled",
      title: "You're playing " + (M.id === 'Band' ? 'this ' : 'this ') + M.when,
      action: /*#__PURE__*/React.createElement("button", {
        onClick: () => go('team', 'Schedule'),
        style: {
          alignSelf: 'flex-start',
          border: 0,
          background: 'none',
          padding: '4px 0 0',
          color: 'var(--accent)',
          font: '600 14px/1 var(--font-sans)',
          cursor: 'pointer'
        }
      }, "See schedule")
    }, myRoles.join(' and '), " \xB7 ", M.id === 'Band' ? 'soundcheck 18:30, on stage 20:30.' : 'run-through 9:15, service 10:00.') : /*#__PURE__*/React.createElement(Banner, {
      tone: "unscheduled",
      title: "You're not playing this " + M.when,
      action: /*#__PURE__*/React.createElement("button", {
        onClick: () => go('team', 'Schedule'),
        style: {
          alignSelf: 'flex-start',
          border: 0,
          background: 'none',
          padding: '4px 0 0',
          color: 'var(--accent)',
          font: '600 14px/1 var(--font-sans)',
          cursor: 'pointer'
        }
      }, "See schedule")
    }, nextMine ? 'Next: ' + nextMine + '. ' : '', "You can still practise the ", M.id === 'Band' ? 'setlist' : 'lineup', "."), /*#__PURE__*/React.createElement(Card, {
      padding: 18,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 14
      }
    }, /*#__PURE__*/React.createElement(ProgressRing, {
      value: mine,
      total: songs.length,
      size: 56
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-headline)'
      }
    }, mine === songs.length ? "You're ready for " + M.when : songs.length - mine + ' songs left to practise'), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-subhead)',
        color: 'var(--text-secondary)'
      }
    }, M.solo ? 'Your practice set' : myRoles.length ? M.team + ' · you\'re on ' + myRoles.filter(r => r !== 'Leader').join(', ').toLowerCase() : M.team + ' · not playing this time'))), !M.solo && /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex'
      }
    }, window.PL.people.map((p, i) => /*#__PURE__*/React.createElement(Avatar, {
      key: p.name,
      name: p.name,
      size: 30,
      ring: true,
      ready: teamReady[i],
      style: {
        marginLeft: i ? -6 : 0
      }
    }))), /*#__PURE__*/React.createElement("span", {
      style: {
        flex: 1,
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "3 of 5 teammates ready"), leader && /*#__PURE__*/React.createElement("button", {
      onClick: () => go('team', 'Schedule'),
      style: {
        border: 0,
        background: 'none',
        padding: 0,
        color: 'var(--accent)',
        font: '600 14px/1 var(--font-sans)',
        cursor: 'pointer',
        display: 'flex',
        alignItems: 'center',
        gap: 4
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "pencil",
      size: 14
    }), "Edit team")), /*#__PURE__*/React.createElement(Button, {
      size: "lg",
      icon: "play",
      full: true,
      onClick: () => {
        window.PL.stageSet = null;
        go('stage');
      }
    }, "Start stage mode")), /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "Lineup \xB7 5 songs"
    }, songs.map((s, i) => /*#__PURE__*/React.createElement(SongRow, {
      key: s.id,
      index: i + 1,
      title: s.title,
      artist: s.artist,
      keyName: plPart() === 'Drums' ? String(s.bpm) : s.key,
      time: s.time,
      tempo: plPart() === 'Drums' ? null : s.bpm,
      artist: plPart() === 'Drums' ? s.feel : s.artist,
      ready: !!ready[s.id],
      onClick: () => go('song', s.id)
    }))), /*#__PURE__*/React.createElement(Card, {
      variant: "tint",
      padding: 16,
      style: {
        display: 'flex',
        gap: 12
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        color: 'var(--accent)'
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "scroll-text",
      size: 20
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 4
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: '600 15px/20px var(--font-sans)',
        color: 'var(--accent-soft-text)'
      }
    }, M.noteTitle), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-subhead)',
        color: 'var(--text-primary)'
      }
    }, M.note)))));
  }
  window.SundayScreen = SundayScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/SundayScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/TeamScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    SegmentedControl,
    PostCard,
    IconButton,
    ListGroup,
    ListRow,
    Avatar,
    Badge,
    Sheet,
    TextField,
    Switch,
    Button,
    LeaveSheet
  } = window.PraiseLineupDesignSystem_3c8864;
  function TeamScreen({
    initial,
    schedule,
    setSchedule,
    me,
    leader,
    back,
    onLeft
  }) {
    const [leave, setLeave] = React.useState(false);
    const [t, setT] = React.useState(initial || 'Feed');
    const [prayed, setPrayed] = React.useState(false);
    const [compose, setCompose] = React.useState(false);
    const [kind, setKind] = React.useState('Prayer');
    return /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        height: '100%',
        overflow: 'auto'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      eyebrow: "Riverside Church",
      title: "Sunday band",
      backLabel: back ? 'Groups' : undefined,
      onBack: back,
      trailing: t === 'Feed' ? /*#__PURE__*/React.createElement(IconButton, {
        icon: "square-pen",
        label: "New post",
        variant: "tinted",
        size: 36,
        onClick: () => setCompose(true)
      }) : null
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 14px'
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      options: ['Feed', 'Schedule', 'Members'],
      value: t,
      onChange: setT
    }))), /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 120px',
        display: 'flex',
        flexDirection: 'column',
        gap: 12
      }
    }, t === 'Feed' && /*#__PURE__*/React.createElement(React.Fragment, null, /*#__PURE__*/React.createElement(PostCard, {
      type: "announcement",
      pinned: true,
      author: "Anna Visser",
      role: "Leader",
      time: "1h",
      body: "Run-through at 9:15 on Sunday. Ruth, the click is on in-ears this week."
    }), /*#__PURE__*/React.createElement(PostCard, {
      type: "prayer",
      author: "Esther de Vries",
      role: "Vocals",
      time: "3h",
      body: "Please pray for my mum's surgery on Thursday.",
      praying: prayed ? 6 : 5,
      prayed: prayed,
      onPray: () => setPrayed(!prayed),
      expires: "Expires 26 Nov"
    }), /*#__PURE__*/React.createElement(PostCard, {
      type: "devotion",
      author: "Daniel Bakker",
      role: "Keys",
      time: "Yesterday",
      verse: "\u201CBehold, I am making all things new.\u201D Revelation 21:5",
      body: "A thought for this week as we learn Be Thou My Vision together.",
      onMenu: () => {}
    }), window.PL.modeName === 'Church' && /*#__PURE__*/React.createElement("p", {
      style: {
        margin: '8px 16px 0',
        textAlign: 'center',
        font: 'var(--type-scripture)',
        fontSize: 16,
        color: 'var(--text-secondary)'
      }
    }, "\u201CSing to him a new song; play skillfully, and shout for joy.\u201D Psalm 33:3")), t === 'Schedule' && /*#__PURE__*/React.createElement(ScheduleView, {
      schedule: schedule,
      setSchedule: setSchedule,
      me: me,
      leader: leader
    }), t === 'Members' && /*#__PURE__*/React.createElement(ListGroup, {
      inset: false,
      header: "5 members",
      footer: "Invite with a link or the code RVS-4K2."
    }, window.PL.people.map(p => /*#__PURE__*/React.createElement(ListRow, {
      key: p.name,
      title: p.name,
      subtitle: p.role,
      accessory: /*#__PURE__*/React.createElement(Avatar, {
        name: p.name,
        size: 32
      })
    }))), t === 'Members' && /*#__PURE__*/React.createElement(Button, {
      variant: "plain",
      full: true,
      style: {
        color: 'var(--danger)'
      },
      onClick: () => setLeave(true)
    }, "Leave Riverside Church")), /*#__PURE__*/React.createElement(Sheet, {
      open: compose,
      title: "New post",
      onClose: () => setCompose(false),
      footer: /*#__PURE__*/React.createElement(Button, {
        full: true,
        onClick: () => setCompose(false)
      }, "Post to Sunday band")
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 14
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      options: leader ? ['Prayer', 'Devotion', 'Announcement'] : ['Prayer', 'Devotion'],
      value: kind,
      onChange: setKind
    }), /*#__PURE__*/React.createElement(TextField, {
      multiline: true,
      rows: 4,
      placeholder: kind === 'Prayer' ? 'What can the team pray for?' : 'Share with your team'
    }), kind === 'Prayer' && /*#__PURE__*/React.createElement(ListGroup, {
      inset: false
    }, /*#__PURE__*/React.createElement(ListRow, {
      title: "Keep after 30 days",
      subtitle: "Prayer requests expire by default",
      accessory: /*#__PURE__*/React.createElement(Switch, {
        checked: false
      })
    })))), /*#__PURE__*/React.createElement(LeaveSheet, {
      open: leave,
      groupName: "Riverside Church",
      onlyLeader: leader,
      onClose: () => setLeave(false),
      onLeave: () => {
        setLeave(false);
        onLeft && onLeft('church');
      },
      onHandOver: () => setLeave(false)
    }));
  }
  window.TeamScreen = TeamScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/TeamScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/ToolsScreen.jsx
try { (() => {
(() => {
  const {
    NavBar,
    SegmentedControl,
    Card,
    BeatLights,
    Stepper,
    Button,
    IconButton,
    Icon,
    TempoPanel
  } = window.PraiseLineupDesignSystem_3c8864;
  function Metronome() {
    const [mode, setMode] = React.useState('Lineup');
    const [i, setI] = React.useState(0);
    const [on, setOn] = React.useState(false);
    const [tempos, setTempos] = React.useState({});
    const [free, setFree] = React.useState({
      bpm: 72,
      time: '4/4'
    });
    const s = PL.songs[i],
      next = PL.songs[i + 1];
    const lineup = mode === 'Lineup';
    const bpm = lineup ? tempos[s.id] || s.bpm : free.bpm;
    const time = lineup ? s.time : free.time;
    const setBpm = v => lineup ? setTempos(t => ({
      ...t,
      [s.id]: v
    })) : setFree(f => ({
      ...f,
      bpm: v
    }));
    const beat = useClick(bpm, time, on);
    const tap = useTap(setBpm);
    return /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 14
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      size: "sm",
      options: [{
        value: 'Lineup',
        label: window.PL.mode().home
      }, {
        value: 'Free',
        label: 'Free'
      }],
      value: mode,
      onChange: setMode
    }), /*#__PURE__*/React.createElement(TempoPanel, {
      title: lineup ? s.title : 'Free tempo',
      feel: lineup ? s.feel : undefined,
      bpm: bpm,
      teamBpm: lineup ? s.bpm : undefined,
      time: time,
      subdivision: lineup ? s.sub : undefined,
      countIn: lineup ? s.countIn : undefined,
      playing: on,
      beat: beat,
      onToggle: () => setOn(!on),
      onTempo: setBpm,
      onTap: tap,
      onSaveTeam: lineup && PL.leader ? () => {} : undefined,
      onPrev: lineup ? i > 0 ? () => setI(i - 1) : null : undefined,
      onNext: lineup ? next ? () => setI(i + 1) : null : undefined,
      accessory: lineup ? null : /*#__PURE__*/React.createElement("div", {
        style: {
          width: 200
        }
      }, /*#__PURE__*/React.createElement(SegmentedControl, {
        size: "sm",
        options: ['2/4', '3/4', '4/4', '6/8'],
        value: free.time,
        onChange: v => setFree(f => ({
          ...f,
          time: v
        }))
      }))
    }), lineup && /*#__PURE__*/React.createElement(React.Fragment, null, /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        alignItems: 'center',
        padding: '0 6px'
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        flex: 1,
        font: '600 13px/18px var(--font-sans)',
        color: 'var(--text-secondary)'
      }
    }, window.PL.mode().eyebrow.split(' · ')[0], " \xB7 tap a song to load it")), /*#__PURE__*/React.createElement(Card, {
      padding: 6
    }, PL.songs.map((x, k) => {
      const cur = k === i;
      const t = tempos[x.id] || x.bpm;
      return /*#__PURE__*/React.createElement("button", {
        key: x.id,
        type: "button",
        onClick: () => setI(k),
        style: {
          display: 'flex',
          width: '100%',
          alignItems: 'center',
          gap: 12,
          padding: '12px 12px',
          border: 0,
          borderRadius: 14,
          cursor: 'pointer',
          textAlign: 'left',
          background: cur ? 'var(--accent-soft)' : 'transparent',
          color: 'var(--text-primary)'
        }
      }, /*#__PURE__*/React.createElement("span", {
        style: {
          width: 18,
          font: '500 15px/1 var(--font-mono)',
          color: cur ? 'var(--accent)' : 'var(--text-tertiary)'
        }
      }, k + 1), /*#__PURE__*/React.createElement("span", {
        style: {
          flex: 1,
          minWidth: 0,
          font: cur ? 'var(--type-headline)' : 'var(--type-body)',
          whiteSpace: 'nowrap',
          overflow: 'hidden',
          textOverflow: 'ellipsis'
        }
      }, x.title), /*#__PURE__*/React.createElement("span", {
        style: {
          font: '700 22px/1 var(--font-sans)',
          fontVariantNumeric: 'tabular-nums',
          color: t !== x.bpm ? 'var(--warning-soft-text)' : 'var(--text-primary)'
        }
      }, t), /*#__PURE__*/React.createElement("span", {
        style: {
          width: 30,
          font: '500 13px/1 var(--font-sans)',
          color: 'var(--text-secondary)',
          textAlign: 'right'
        }
      }, x.time));
    }))));
  }
  function Tuner() {
    const [c, setC] = React.useState(-8);
    React.useEffect(() => {
      const id = setInterval(() => setC(x => Math.max(-30, Math.min(30, x * 0.7 + (Math.random() - 0.5) * 8))), 300);
      return () => clearInterval(id);
    }, []);
    const inTune = Math.abs(c) < 4;
    return /*#__PURE__*/React.createElement(Card, {
      padding: 24,
      style: {
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        gap: 18
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        font: '700 96px/1 var(--font-sans)',
        color: inTune ? 'var(--accent)' : 'var(--text-primary)'
      }
    }, "A"), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        width: '100%',
        height: 54
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        left: 0,
        right: 0,
        top: 26,
        height: 2,
        background: 'var(--border-strong)'
      }
    }), [-40, -20, 0, 20, 40].map(t => /*#__PURE__*/React.createElement("div", {
      key: t,
      style: {
        position: 'absolute',
        left: 50 + t * 1.2 + '%',
        top: t ? 18 : 12,
        width: 2,
        height: t ? 18 : 30,
        background: t ? 'var(--border-strong)' : 'var(--accent)'
      }
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        left: 'calc(' + (50 + c * 1.2) + '% - 2px)',
        top: 4,
        width: 4,
        height: 46,
        borderRadius: 2,
        background: inTune ? 'var(--accent)' : 'var(--dawn-500)',
        transition: 'left 280ms var(--ease-out)'
      }
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-headline)',
        color: inTune ? 'var(--accent)' : 'var(--dawn-600)'
      }
    }, inTune ? 'In tune' : Math.abs(Math.round(c)) + ' cents ' + (c < 0 ? 'flat' : 'sharp')), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        gap: 8
      }
    }, ['E', 'A', 'D', 'G', 'B', 'E'].map((n, i) => /*#__PURE__*/React.createElement("span", {
      key: i,
      style: {
        width: 40,
        height: 40,
        borderRadius: '50%',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        font: '700 15px/1 var(--font-sans)',
        background: i === 1 ? 'var(--accent)' : 'var(--surface-sunken)',
        color: i === 1 ? 'var(--text-on-accent)' : 'var(--text-primary)'
      }
    }, n))));
  }
  function Player() {
    const [on, setOn] = React.useState(false);
    const bars = Array.from({
      length: 48
    }, (_, i) => 0.25 + Math.abs(Math.sin(i * 1.7) * Math.cos(i * 0.4)) * 0.75);
    return /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 14
      }
    }, /*#__PURE__*/React.createElement(Card, {
      padding: 18,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 16
      }
    }, /*#__PURE__*/React.createElement("div", null, /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-headline)'
      }
    }, "be-thou-my-vision-demo.m4a"), /*#__PURE__*/React.createElement("div", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "Stays on this iPhone. Never uploaded.")), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'relative',
        display: 'flex',
        alignItems: 'center',
        gap: 2,
        height: 64
      }
    }, bars.map((h, i) => /*#__PURE__*/React.createElement("span", {
      key: i,
      style: {
        flex: 1,
        height: h * 100 + '%',
        borderRadius: 2,
        background: i >= 12 && i < 30 ? 'var(--accent)' : 'var(--border-strong)'
      }
    })), /*#__PURE__*/React.createElement("span", {
      style: {
        position: 'absolute',
        left: '25%',
        top: -4,
        bottom: -4,
        width: 3,
        borderRadius: 2,
        background: 'var(--dawn-500)'
      }
    }), /*#__PURE__*/React.createElement("span", {
      style: {
        position: 'absolute',
        left: '62.5%',
        top: -4,
        bottom: -4,
        width: 3,
        borderRadius: 2,
        background: 'var(--dawn-500)'
      }
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        justifyContent: 'center'
      }
    }, /*#__PURE__*/React.createElement(IconButton, {
      icon: on ? 'pause' : 'play',
      label: "Play",
      variant: "filled",
      size: 60,
      onClick: () => setOn(!on)
    }))), /*#__PURE__*/React.createElement(Card, {
      padding: 18,
      style: {
        display: 'flex',
        justifyContent: 'space-around'
      }
    }, /*#__PURE__*/React.createElement(Stepper, {
      value: "+2",
      caption: "semitones"
    }), /*#__PURE__*/React.createElement(Stepper, {
      value: "85",
      unit: "%",
      caption: "tempo"
    })));
  }
  function ToolsScreen() {
    const [t, setT] = React.useState('Metronome');
    return /*#__PURE__*/React.createElement("div", {
      style: {
        height: '100%',
        overflow: 'auto'
      }
    }, /*#__PURE__*/React.createElement(NavBar, {
      safeTop: 54,
      title: "Tools"
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 14px'
      }
    }, /*#__PURE__*/React.createElement(SegmentedControl, {
      options: ['Metronome', 'Tuner', 'Player'],
      value: t,
      onChange: setT
    }))), /*#__PURE__*/React.createElement("div", {
      style: {
        padding: '0 16px 120px'
      }
    }, t === 'Metronome' ? /*#__PURE__*/React.createElement(Metronome, null) : t === 'Tuner' ? /*#__PURE__*/React.createElement(Tuner, null) : /*#__PURE__*/React.createElement(Player, null)));
  }
  window.ToolsScreen = ToolsScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/ToolsScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/WelcomeScreen.jsx
try { (() => {
(() => {
  const {
    Button,
    TextField,
    Icon,
    ChoiceCard,
    Card,
    SegmentedControl
  } = window.PraiseLineupDesignSystem_3c8864;
  const pageS = {
    height: '100%',
    overflow: 'auto',
    display: 'flex',
    flexDirection: 'column',
    padding: '64px 20px 40px',
    gap: 14,
    background: 'var(--bg-app)',
    boxSizing: 'border-box'
  };
  const h1S = {
    margin: '4px 0 0',
    font: 'var(--type-display-l)',
    letterSpacing: 'var(--tracking-display)'
  };
  const pS = {
    margin: 0,
    font: 'var(--type-callout)',
    color: 'var(--text-secondary)',
    textWrap: 'pretty'
  };
  const apple = (label, onClick) => /*#__PURE__*/React.createElement("button", {
    onClick: onClick,
    style: {
      height: 54,
      borderRadius: 999,
      border: 0,
      background: '#000',
      color: '#fff',
      font: '600 17px/1 var(--font-sans)',
      cursor: 'pointer',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 8
    }
  }, /*#__PURE__*/React.createElement(Icon, {
    name: "apple",
    size: 18
  }), label);
  const age = /*#__PURE__*/React.createElement("label", {
    style: {
      display: 'flex',
      alignItems: 'center',
      gap: 10,
      font: 'var(--type-subhead)'
    }
  }, /*#__PURE__*/React.createElement("input", {
    type: "checkbox",
    defaultChecked: true,
    style: {
      accentColor: 'var(--accent)',
      width: 22,
      height: 22
    }
  }), "I am 16 or older");
  function Back({
    to
  }) {
    return /*#__PURE__*/React.createElement("button", {
      onClick: to,
      style: {
        alignSelf: 'flex-start',
        border: 0,
        background: 'none',
        color: 'var(--accent)',
        font: 'var(--type-body)',
        display: 'flex',
        alignItems: 'center',
        gap: 2,
        padding: 0,
        cursor: 'pointer'
      }
    }, /*#__PURE__*/React.createElement(Icon, {
      name: "chevron-left",
      size: 22
    }), "Back");
  }
  function WelcomeScreen({
    done,
    initial
  }) {
    const [step, setStep] = React.useState(initial || 'welcome');
    const [code, setCode] = React.useState('K7Q-4MD');
    const [part, setPart] = React.useState('Drums');
    const [joinState, setJoinState] = React.useState('ok');
    const finish = m => {
      window.PL.setMode && window.PL.setMode(m);
      done();
    };
    if (step === 'choose') return /*#__PURE__*/React.createElement("div", {
      style: pageS
    }, /*#__PURE__*/React.createElement(Back, {
      to: () => setStep('welcome')
    }), /*#__PURE__*/React.createElement("h1", {
      style: h1S
    }, "How will you play?"), /*#__PURE__*/React.createElement("p", {
      style: pS
    }, "You can add a band or a church team later."), /*#__PURE__*/React.createElement(ChoiceCard, {
      icon: "user",
      title: "Just me",
      subtitle: "Your own songs, practice and stage mode. No account needed.",
      onClick: () => finish('Just me')
    }), /*#__PURE__*/React.createElement(ChoiceCard, {
      icon: "music-2",
      title: "With my band",
      subtitle: "Shared songs, lineups, gigs and rehearsals.",
      onClick: () => setStep('band-new')
    }), /*#__PURE__*/React.createElement(ChoiceCard, {
      icon: "church",
      title: "With my church team",
      subtitle: "Sunday lineups, the rota and the team feed.",
      onClick: () => setStep('church-new')
    }), /*#__PURE__*/React.createElement(ChoiceCard, {
      icon: "ticket",
      title: "Join with a code or link",
      subtitle: "Your leader sent you an invite.",
      onClick: () => setStep('join')
    }));
    if (step === 'band-new') return /*#__PURE__*/React.createElement("div", {
      style: pageS
    }, /*#__PURE__*/React.createElement(Back, {
      to: () => setStep('choose')
    }), /*#__PURE__*/React.createElement("h1", {
      style: h1S
    }, "Start your band"), /*#__PURE__*/React.createElement(TextField, {
      label: "Band name",
      value: "The Wanderers"
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        fontWeight: 500,
        color: 'var(--text-secondary)'
      }
    }, "Your part"), /*#__PURE__*/React.createElement(SegmentedControl, {
      size: "sm",
      options: ['Guitar', 'Keys', 'Bass', 'Drums', 'Vocals'],
      value: part,
      onChange: setPart
    })), age, /*#__PURE__*/React.createElement("p", {
      style: pS
    }, "Your bandmates join free."), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }), apple('Sign in with Apple and start', () => setStep('invite-band')));
    if (step === 'church-new') return /*#__PURE__*/React.createElement("div", {
      style: pageS
    }, /*#__PURE__*/React.createElement(Back, {
      to: () => setStep('choose')
    }), /*#__PURE__*/React.createElement("h1", {
      style: h1S
    }, "Create a church"), /*#__PURE__*/React.createElement(TextField, {
      label: "Church name",
      value: "Riverside Church"
    }), /*#__PURE__*/React.createElement(TextField, {
      label: "Country",
      value: "Netherlands"
    }), /*#__PURE__*/React.createElement(TextField, {
      label: "CCLI licence (optional)",
      value: "1234567",
      mono: true
    }), /*#__PURE__*/React.createElement(TextField, {
      label: "First team",
      value: "Sunday band"
    }), age, /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }), apple('Sign in with Apple and create', () => setStep('invite-church')));
    if (step === 'invite-band' || step === 'invite-church') {
      const band = step === 'invite-band';
      return /*#__PURE__*/React.createElement("div", {
        style: pageS
      }, /*#__PURE__*/React.createElement("h1", {
        style: {
          ...h1S,
          marginTop: 40
        }
      }, band ? 'Invite your band' : 'Invite your team'), /*#__PURE__*/React.createElement("p", {
        style: pS
      }, band ? 'Send this to your bandmates. Joining is free.' : 'Send this to your worship team. Joining is free.'), /*#__PURE__*/React.createElement(Card, {
        padding: 20,
        style: {
          display: 'flex',
          flexDirection: 'column',
          gap: 8,
          alignItems: 'flex-start'
        }
      }, /*#__PURE__*/React.createElement("span", {
        style: {
          font: '500 34px/1 var(--font-mono)',
          letterSpacing: '.04em'
        }
      }, band ? 'K7Q-4MD' : 'RVS-4K2'), /*#__PURE__*/React.createElement("span", {
        style: {
          font: 'var(--type-footnote)',
          color: 'var(--text-secondary)'
        }
      }, "Valid for a week."), /*#__PURE__*/React.createElement(Button, {
        variant: "tinted",
        size: "sm",
        icon: "share"
      }, "Share invite link")), /*#__PURE__*/React.createElement("div", {
        style: {
          flex: 1
        }
      }), /*#__PURE__*/React.createElement(Button, {
        size: "lg",
        full: true,
        onClick: () => finish(band ? 'Band' : 'Church')
      }, "Done"));
    }
    if (step === 'join') return /*#__PURE__*/React.createElement("div", {
      style: pageS
    }, /*#__PURE__*/React.createElement(Back, {
      to: () => setStep('choose')
    }), /*#__PURE__*/React.createElement("h1", {
      style: h1S
    }, "Join with a code"), /*#__PURE__*/React.createElement(TextField, {
      label: "Code",
      mono: true,
      value: code,
      onChange: v => setCode(v.toUpperCase().slice(0, 7))
    }), /*#__PURE__*/React.createElement(SegmentedControl, {
      size: "sm",
      options: [{
        value: 'ok',
        label: 'Valid'
      }, {
        value: 'expired',
        label: 'Expired'
      }, {
        value: 'member',
        label: 'Already in'
      }],
      value: joinState,
      onChange: setJoinState
    }), joinState === 'ok' && /*#__PURE__*/React.createElement(Card, {
      padding: 16,
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 10
      }
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-headline)'
      }
    }, "The Wanderers \xB7 Band"), /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-footnote)',
        color: 'var(--text-secondary)'
      }
    }, "Sam Mulder invited you"), age), joinState === 'expired' && /*#__PURE__*/React.createElement(Card, {
      variant: "tint",
      padding: 16
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-subhead)'
      }
    }, "This invite has expired. Ask Sam for a new code.")), joinState === 'member' && /*#__PURE__*/React.createElement(Card, {
      variant: "tint",
      padding: 16
    }, /*#__PURE__*/React.createElement("span", {
      style: {
        font: 'var(--type-subhead)'
      }
    }, "You're already in The Wanderers.")), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }), joinState === 'ok' ? apple('Sign in with Apple and join', () => finish('Band')) : /*#__PURE__*/React.createElement(Button, {
      size: "lg",
      full: true,
      variant: "secondary",
      onClick: () => setStep('choose')
    }, "Back"));
    return /*#__PURE__*/React.createElement("div", {
      style: {
        height: '100%',
        display: 'flex',
        flexDirection: 'column',
        padding: '112px 28px 36px',
        background: 'var(--green-950)',
        color: '#EEF1EA',
        boxSizing: 'border-box'
      }
    }, /*#__PURE__*/React.createElement("img", {
      src: "../../assets/logos/praise-lineup-lockup-reversed.svg",
      alt: "Praise Lineup",
      style: {
        width: 220,
        alignSelf: 'flex-start',
        marginLeft: -4
      }
    }), /*#__PURE__*/React.createElement("p", {
      style: {
        margin: '10px 0 0',
        font: 'var(--type-tagline)',
        color: '#C9D6CB'
      }
    }, "Make a joyful noise."), /*#__PURE__*/React.createElement("h1", {
      style: {
        margin: '34px 0 0',
        font: 'var(--type-display-xl)',
        letterSpacing: 'var(--tracking-display)',
        color: 'var(--sprout-400)'
      }
    }, "Your lineup, in your key, ready to play."), /*#__PURE__*/React.createElement("p", {
      style: {
        margin: '16px 0 0',
        font: '500 17px/1.4 var(--font-sans)',
        color: '#C9D6CB'
      }
    }, "Charts, a click and a stage view that works without Wi-Fi. For you, your band or your church team."), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1
      }
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        display: 'flex',
        flexDirection: 'column',
        gap: 6
      }
    }, /*#__PURE__*/React.createElement("button", {
      onClick: () => setStep('choose'),
      style: {
        height: 56,
        borderRadius: 999,
        border: 0,
        background: 'var(--sprout-400)',
        color: 'var(--green-950)',
        font: '700 17px/1 var(--font-sans)',
        cursor: 'pointer'
      }
    }, "Get started"), /*#__PURE__*/React.createElement("button", {
      onClick: () => setStep('join'),
      style: {
        height: 48,
        border: 0,
        background: 'none',
        color: 'var(--sprout-300)',
        font: '600 16px/1 var(--font-sans)',
        cursor: 'pointer'
      }
    }, "I have an invite code")));
  }
  window.WelcomeScreen = WelcomeScreen;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/WelcomeScreen.jsx", error: String((e && e.message) || e) }); }

// ui_kits/ios/data.js
try { (() => {
window.PL = function () {
  const KEYS = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
  const FLAT_KEYS = ['F', 'B♭', 'E♭', 'A♭', 'D♭'];
  const people = [{
    name: 'Anna Visser',
    role: 'Leader · Acoustic guitar'
  }, {
    name: 'Daniel Bakker',
    role: 'Keys'
  }, {
    name: 'Ruth Jansen',
    role: 'Drums'
  }, {
    name: 'Mark de Boer',
    role: 'Bass'
  }, {
    name: 'Esther de Vries',
    role: 'Vocals'
  }];
  const songs = [{
    id: 'holy',
    title: 'Holy, Holy, Holy',
    artist: 'Reginald Heber',
    key: 'D',
    time: '4/4',
    bpm: 92,
    starter: true,
    ready: true,
    credits: ['Words: Reginald Heber (1826) · Music: John B. Dykes (1861)', 'Public domain · Songbook', 'CCLI Licence 1234567'],
    sections: [{
      label: 'Verse 1',
      lines: ['[D]Holy, holy, [Bm]holy! [G]Lord God Al[D]mighty!', 'Early in the [A]morning our [D]song shall rise to [A]Thee;', '[D]Holy, holy, [Bm]holy, [G]merciful and [D]mighty!', '[G]God in three [D]Persons, [A]blessèd Trini[D]ty!']
    }, {
      label: 'Verse 2',
      lines: ['[D]Holy, holy, [Bm]holy! [G]All the saints a[D]dore Thee,', 'Casting down their [A]golden crowns a[D]round the glassy [A]sea;']
    }, {
      repeat: 'Verse 1'
    }]
  }, {
    id: 'fount',
    title: 'Come Thou Fount',
    artist: 'Robert Robinson',
    key: 'D',
    time: '3/4',
    bpm: 90,
    starter: true,
    ready: true,
    credits: ['Words: Robert Robinson (1758)', 'Public domain · Songbook'],
    sections: [{
      label: 'Verse 1',
      lines: ['[D]Come, Thou Fount of [G]every [D]blessing,', 'Tune my heart to [A]sing Thy [D]grace;', '[D]Streams of mercy, [G]never [D]ceasing,', 'Call for songs of [A]loudest [D]praise.']
    }, {
      label: 'Chorus',
      lines: ['[G]Teach me some me[D]lodious sonnet,', '[G]Sung by flaming [A]tongues a[D]bove.']
    }]
  }, {
    id: 'vision',
    title: 'Be Thou My Vision',
    artist: 'Traditional Irish',
    key: 'D',
    time: '3/4',
    bpm: 84,
    starter: true,
    ready: false,
    credits: ['Words: Irish, tr. Mary E. Byrne (1905)', 'Public domain · Songbook'],
    sections: [{
      label: 'Verse 1',
      lines: ['[D]Be Thou my [G]vision, O [D]Lord of my [A]heart;', '[D]Naught be all [G]else to me, [D]save that Thou [A]art.', '[Bm]Thou my best [G]thought, by [D]day or by [A]night,', '[G]Waking or [D]sleeping, Thy [A]presence my [D]light.']
    }]
  }, {
    id: 'well',
    title: 'It Is Well with My Soul',
    artist: 'Horatio Spafford',
    key: 'C',
    time: '4/4',
    bpm: 76,
    starter: true,
    ready: false,
    credits: ['Words: Horatio G. Spafford (1873) · Music: Philip P. Bliss (1876)', 'Public domain · Songbook'],
    sections: [{
      label: 'Verse 1',
      lines: ['When [C]peace like a [F]river at[C]tendeth my way,', 'When [C]sorrows like [Am]sea billows [D7]roll;[G]', '[C]Whatever my [F]lot, Thou hast [C]taught me to [Am]say,', 'It is [C]well, it is [G7]well with my [C]soul.']
    }, {
      label: 'Chorus',
      note: 'build',
      lines: ['It is [C]well [G]with my [C]soul,', 'It is [F]well, it is [G]well with my [C]soul.']
    }, {
      label: 'Verse 3',
      lines: [{
        text: 'My [C]sin, oh, the [F]bliss of this [C]glorious thought!',
        note: 'softly here'
      }, 'My [C]sin, not in [Am]part but the [D7]whole,[G]']
    }, {
      repeat: 'Chorus'
    }]
  }, {
    id: 'grace',
    title: 'Amazing Grace',
    artist: 'John Newton',
    key: 'G',
    time: '3/4',
    bpm: 72,
    starter: true,
    ready: false,
    credits: ['Words: John Newton (1779)', 'Public domain · Songbook', 'CCLI Licence 1234567'],
    sections: [{
      label: 'Verse 1',
      lines: ['A[G]mazing [G7]grace, how [C]sweet the [G]sound', 'That [G]saved a [Em]wretch like [D]me!', 'I [G]once was [G7]lost, but [C]now am [G]found;', 'Was [G]blind, but [D]now I [G]see.']
    }, {
      label: 'Verse 2',
      lines: ['\'Twas [G]grace that [G7]taught my [C]heart to [G]fear,', 'And [G]grace my [Em]fears re[D]lieved;', 'How [G]precious [G7]did that [C]grace ap[G]pear', 'The [G]hour I [D]first be[G]lieved.']
    }, {
      label: 'Verse 3',
      lines: ['Through [G]many [G7]dangers, [C]toils and [G]snares,', 'I [G]have al[Em]ready [D]come;', '\'Tis [G]grace hath [G7]brought me [C]safe thus [G]far,', 'And [G]grace will [D]lead me [G]home.']
    }, {
      repeat: 'Verse 1'
    }]
  }];
  const addNote = (id, si, li, note) => {
    const s = songs.find(x => x.id === id);
    const l = s.sections[si].lines[li];
    s.sections[si].lines[li] = typeof l === 'string' ? {
      text: l,
      note
    } : {
      ...l,
      note
    };
  };
  const stageNotes = {
    holy: 'Keys pad intro, 4 bars. Full band from verse 2.',
    fount: 'Ruth: brushes on verse 1, sticks from the chorus.',
    vision: 'Pray after this song. Keys hold a pad into It Is Well.',
    well: 'Last chorus a cappella. Watch Anna for the cut-off.',
    grace: 'Anna on capo 2. Slow and gentle.'
  };
  songs.forEach(s => {
    s.stageNote = stageNotes[s.id];
  });
  const drums = {
    holy: ['Straight 8ths · toms build into verse 2', '8ths', 1],
    fount: ['Brushes verse 1, sticks from the chorus', '8ths', 1],
    vision: ['Gentle 6-feel · rides on cymbals', 'Triplets', 1],
    well: ['Half-time chorus · out on last chorus', '8ths', 2],
    grace: ['Cross-stick waltz · drums out verse 3', '8ths', 1]
  };
  songs.forEach(s => {
    const d = drums[s.id];
    if (d) {
      s.feel = d[0];
      s.sub = d[1];
      s.countIn = d[2];
    }
  });
  addNote('holy', 0, 0, 'keys only');
  songs[0].sections[1].note = 'full band';
  songs[1].sections[1].note = 'build';
  addNote('vision', 0, 3, 'slow down, hold last chord');
  addNote('grace', 0, 1, 'softly here');
  songs[4].sections[2].note = 'drums out';
  const custom = [];
  const SH = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'],
    FL = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'],
    IDX = {
      C: 0,
      D: 2,
      E: 4,
      F: 5,
      G: 7,
      A: 9,
      B: 11
    };
  const tNote = (n, by, f) => {
    const m = n.match(/^([A-G])([#b♯♭]?)$/);
    if (!m) return n;
    let i = IDX[m[1]] + (/[#♯]/.test(m[2]) ? 1 : /[b♭]/.test(m[2]) ? -1 : 0);
    i = ((i + by) % 12 + 12) % 12;
    return (f ? FL : SH)[i];
  };
  const tChord = (c, by, f) => {
    const m = c.match(/^([A-G][#b♯♭]?)([^/]*)(?:\/([A-G][#b♯♭]?))?$/);
    if (!m) return c;
    return tNote(m[1], by, f) + m[2] + (m[3] ? '/' + tNote(m[3], by, f) : '');
  };
  const transposeLine = (l, by, f) => {
    const t = typeof l === 'string' ? l : l.text;
    const out = t.replace(/\[([^\]]+)\]/g, (_, c) => '[' + tChord(c, by, f) + ']');
    return typeof l === 'string' ? out : {
      ...l,
      text: out
    };
  };
  const library = songs.concat([{
    id: 'doxology',
    title: 'Doxology',
    artist: 'Thomas Ken',
    key: 'G',
    time: '4/4',
    bpm: 80,
    starter: true
  }, {
    id: 'great',
    title: 'Great Is Thy Faithfulness',
    artist: 'Thomas Chisholm',
    key: 'D',
    time: '3/4',
    bpm: 78,
    starter: true
  }, {
    id: 'blessed',
    title: 'Blessed Assurance',
    artist: 'Fanny Crosby',
    key: 'D',
    time: '9/8',
    bpm: 66,
    starter: true
  }, {
    id: 'riverside',
    title: 'Riverside Benediction',
    artist: 'Anna Visser',
    key: 'A',
    time: '4/4',
    bpm: 70,
    starter: false
  }, {
    id: 'rock',
    title: 'Rock of Ages',
    artist: 'Augustus Toplady',
    key: 'B♭',
    time: '3/4',
    bpm: 74,
    starter: true
  }]);
  // Guitar shapes, low E → high E
  const chords = {
    'C': {
      frets: ['x', 3, 2, 0, 1, 0],
      fingers: [0, 3, 2, 0, 1, 0]
    },
    'D': {
      frets: ['x', 'x', 0, 2, 3, 2],
      fingers: [0, 0, 0, 1, 3, 2]
    },
    'D7': {
      frets: ['x', 'x', 0, 2, 1, 2],
      fingers: [0, 0, 0, 2, 1, 3]
    },
    'E': {
      frets: [0, 2, 2, 1, 0, 0],
      fingers: [0, 2, 3, 1, 0, 0]
    },
    'Em': {
      frets: [0, 2, 2, 0, 0, 0],
      fingers: [0, 2, 3, 0, 0, 0]
    },
    'F': {
      frets: [1, 3, 3, 2, 1, 1],
      fingers: [1, 3, 4, 2, 1, 1],
      barre: {
        fret: 1,
        from: 0,
        to: 5
      }
    },
    'G': {
      frets: [3, 2, 0, 0, 0, 3],
      fingers: [2, 1, 0, 0, 0, 3]
    },
    'G7': {
      frets: [3, 2, 0, 0, 0, 1],
      fingers: [3, 2, 0, 0, 0, 1]
    },
    'A': {
      frets: ['x', 0, 2, 2, 2, 0],
      fingers: [0, 0, 1, 2, 3, 0]
    },
    'A7': {
      frets: ['x', 0, 2, 0, 2, 0],
      fingers: [0, 0, 2, 0, 3, 0]
    },
    'Am': {
      frets: ['x', 0, 2, 2, 1, 0],
      fingers: [0, 0, 2, 3, 1, 0]
    },
    'Bm': {
      frets: ['x', 2, 4, 4, 3, 2],
      fingers: [0, 1, 3, 4, 2, 1],
      barre: {
        fret: 2,
        from: 1,
        to: 5
      }
    },
    'B': {
      frets: ['x', 2, 4, 4, 4, 2],
      fingers: [0, 1, 2, 3, 4, 1],
      barre: {
        fret: 2,
        from: 1,
        to: 5
      }
    }
  };
  const roles = [{
    id: 'Leader',
    icon: 'flag'
  }, {
    id: 'Acoustic guitar',
    icon: 'guitar'
  }, {
    id: 'Keys',
    icon: 'piano'
  }, {
    id: 'Drums',
    icon: 'drum'
  }, {
    id: 'Bass',
    icon: 'guitar'
  }, {
    id: 'Vocals',
    icon: 'mic-vocal'
  }];
  const extra = ['Sam Mulder', 'Lotte Smit'];
  const schedule = [{
    id: 'n1',
    date: 'Sun 1 Nov',
    long: 'Sunday 1 November',
    time: '10:00',
    lineup: 'Published',
    assign: {
      'Leader': 'Anna Visser',
      'Acoustic guitar': 'Anna Visser',
      'Keys': 'Daniel Bakker',
      'Drums': 'Ruth Jansen',
      'Bass': 'Mark de Boer',
      'Vocals': 'Esther de Vries'
    }
  }, {
    id: 'n8',
    date: 'Sun 8 Nov',
    long: 'Sunday 8 November',
    time: '10:00',
    lineup: 'Draft',
    assign: {
      'Leader': 'Anna Visser',
      'Acoustic guitar': 'Anna Visser',
      'Keys': 'Lotte Smit',
      'Drums': 'Ruth Jansen',
      'Bass': 'Mark de Boer',
      'Vocals': 'Esther de Vries'
    }
  }, {
    id: 'n15',
    date: 'Sun 15 Nov',
    long: 'Sunday 15 November',
    time: '10:00',
    lineup: null,
    assign: {
      'Leader': 'Daniel Bakker',
      'Acoustic guitar': 'Sam Mulder',
      'Keys': 'Daniel Bakker',
      'Drums': 'Ruth Jansen',
      'Bass': null,
      'Vocals': 'Esther de Vries'
    }
  }, {
    id: 'n22',
    date: 'Sun 22 Nov',
    long: 'Sunday 22 November',
    time: '10:00',
    lineup: null,
    assign: {
      'Leader': 'Anna Visser',
      'Acoustic guitar': 'Anna Visser',
      'Keys': 'Daniel Bakker',
      'Drums': null,
      'Bass': 'Mark de Boer',
      'Vocals': 'Lotte Smit'
    }
  }];
  const ki = k => KEYS.indexOf(k);
  const shift = (k, by) => KEYS[((ki(k) + by) % 12 + 12) % 12];
  return {
    custom,
    transposeLine,
    roles,
    extra,
    schedule,
    KEYS,
    FLAT_KEYS,
    people,
    songs,
    library,
    chords,
    ki,
    shift
  };
}();
(() => {
  const L = t => t;
  PL.bandSongs = [{
    id: 'river',
    title: 'Down to the River to Pray',
    artist: 'Traditional',
    key: 'D',
    time: '4/4',
    bpm: 80,
    group: 'band',
    feel: 'Gospel shuffle, brushes',
    stageNote: 'A cappella first verse, band in on the chorus.',
    sections: [{
      label: 'Verse',
      lines: ['[D]As I went [G]down in the [D]river to pray,', '[D]Studying a[A]bout that good old way,', 'And [D]who shall [G]wear the [D]starry crown?', '[D]Good Lord, [A]show me the [D]way!']
    }, {
      label: 'Chorus',
      lines: ['O [D]sisters, let\'s go [G]down,', '[D]Let\'s go down, [A]come on down,']
    }]
  }, {
    id: 'rising',
    title: 'House of the Rising Sun',
    artist: 'Traditional',
    key: 'Am',
    time: '6/8',
    bpm: 76,
    group: 'band',
    feel: 'Slow 6/8, arpeggios',
    stageNote: 'Four bars of guitar alone, then all in.',
    sections: [{
      label: 'Verse 1',
      lines: ['There [Am]is a [C]house in [D]New Or[F]leans', 'They [Am]call the [C]Rising [E]Sun,', 'And it\'s [Am]been the [C]ruin of [D]many a poor [F]boy,', 'And [Am]God, I [E]know I\'m [Am]one.']
    }]
  }, {
    id: 'saints',
    title: 'When the Saints Go Marching In',
    artist: 'Traditional',
    key: 'F',
    time: '4/4',
    bpm: 160,
    group: 'band',
    feel: 'Fast two-beat, loud',
    stageNote: 'Everyone sings the last chorus. Big ending.',
    sections: [{
      label: 'Chorus',
      lines: ['Oh, when the [F]saints go marching in,', 'Oh, when the saints go marching [C]in,', 'Oh, Lord, I [F]want to [Bb]be in that number,', 'When the [F]saints go [C]marching [F]in.']
    }]
  }, {
    id: 'wayfaring',
    title: 'Wayfaring Stranger',
    artist: 'Traditional',
    key: 'Em',
    time: '4/4',
    bpm: 72,
    group: 'mine',
    feel: 'Slow, half-time',
    sections: [{
      label: 'Verse 1',
      lines: ['[Em]I am a poor way[Am]faring [Em]stranger,', '[Em]Travelling through this [B7]world of [Em]woe,', 'Yet [Em]there\'s no sickness, [Am]toil nor [Em]danger', '[Em]In that bright [B7]land to which I [Em]go.']
    }]
  }, {
    id: 'scarborough',
    title: 'Scarborough Fair',
    artist: 'Traditional',
    key: 'Am',
    time: '3/4',
    bpm: 96,
    group: 'mine',
    feel: 'Waltz, light',
    sections: [{
      label: 'Verse 1',
      lines: ['[Am]Are you going to [G]Scarborough [Am]Fair?', '[C]Parsley, [Am]sage, rose[D]mary and [Am]thyme,', 'Re[Am]member me to [C]one who lives [G]there,', '[Am]She once [G]was a true love of [Am]mine.']
    }]
  }];
  PL.findSong = id => PL.songs.find(s => s.id === id) || PL.bandSongs.find(s => s.id === id) || (PL.custom || []).find(s => s.id === id);
  PL.gig = {
    title: 'De Kroeg',
    place: 'De Kroeg, Utrecht',
    eyebrow: 'Friday 6 November · 20:30',
    ann: 'Load-in at 19:00 at De Kroeg, Utrecht. Two sets of 45 minutes.',
    sets: [['river', 'rising', 'wayfaring'], ['saints', 'scarborough']]
  };
  PL.openMic = ['wayfaring', 'scarborough', 'fount', 'grace', 'rising'];
  PL.stageSongs = () => {
    const st = PL.stageSet;
    if (!st) return PL.songs;
    if (st.sets) return st.sets.flatMap((set, si) => set.map((id, k) => ({
      ...PL.findSong(id),
      setNo: si + 1,
      setIdx: k + 1,
      setLen: set.length
    })));
    return st.ids.map(PL.findSong);
  };
  PL.lineup = [{
    weekday: 'Sun',
    day: '8',
    title: 'This Sunday',
    kind: 'Service',
    sub: 'Riverside Church · drums · 3 of 5 ready',
    group: 'church'
  }, {
    weekday: 'Tue',
    day: '10',
    title: 'Rehearsal',
    kind: 'Rehearsal',
    sub: 'Studio 3 · you: drums',
    group: 'band',
    groupName: 'The Wanderers'
  }, {
    weekday: 'Sun',
    day: '15',
    title: 'Service',
    kind: 'Service',
    sub: 'Riverside Church · not scheduled',
    group: 'church'
  }, {
    weekday: 'Sat',
    day: '21',
    title: 'A wedding',
    kind: 'Gig',
    sub: 'Amersfoort · 1 set',
    group: 'band',
    groupName: 'The Wanderers'
  }];
  PL.bandPeople = [{
    name: 'Sam Mulder',
    role: 'Leader · Guitar'
  }, {
    name: 'Lotte Smit',
    role: 'Vocals'
  }, {
    name: 'Bram de Wit',
    role: 'Bass'
  }, {
    name: 'Ruth Jansen',
    role: 'Drums'
  }];
  const MODES = {
    'Just me': {
      id: 'Just me',
      solo: true,
      groups: [],
      home: 'Practice',
      tab: 'Practice',
      tabIcon: 'guitar',
      tab4: 'Groups',
      eyebrow: 'Your songs',
      when: 'today',
      group: 'Just me',
      groupWord: null,
      team: null,
      events: 'practice reminders',
      settingsHead: 'Practice',
      me: 'Ruth Jansen'
    },
    'Band': {
      id: 'Band',
      groups: ['band'],
      home: 'Next gig',
      tab: 'Gigs',
      tabIcon: 'calendar',
      tab4: 'Band',
      eyebrow: 'Friday 6 November · 20:30',
      when: 'Friday',
      group: 'The Wanderers',
      groupWord: 'band',
      team: 'The Wanderers',
      events: 'gigs and rehearsals',
      settingsHead: 'Gigs',
      me: 'Ruth Jansen'
    },
    'Church': {
      id: 'Church',
      groups: ['church'],
      home: 'This Sunday',
      tab: 'Sunday',
      tabIcon: 'sun',
      tab4: 'Team',
      eyebrow: 'Sunday 8 November · 10:00',
      when: 'Sunday',
      group: 'Riverside Church',
      groupWord: 'church',
      team: 'Sunday band',
      events: 'services',
      ann: 'Run-through at 9:15. Ruth, the click is on in-ears this week.',
      noteTitle: "Anna's run sheet",
      note: 'Pray after Be Thou My Vision, then keys pad into It Is Well. Last chorus a cappella.',
      settingsHead: 'Sundays'
    },
    'Band + church': {
      id: 'Band + church',
      groups: ['band', 'church'],
      home: 'Lineup',
      tab: 'Lineup',
      tabIcon: 'list-music',
      tab4: 'Groups',
      eyebrow: 'This week',
      when: 'Friday',
      group: 'Two groups',
      groupWord: 'group',
      team: null,
      events: 'dates',
      settingsHead: 'Dates',
      me: 'Ruth Jansen'
    }
  };
  PL.GROUPS = {
    band: {
      id: 'band',
      name: 'The Wanderers',
      kind: 'Band',
      icon: 'music-2',
      sub: 'Band · 4 people · drums',
      code: 'K7Q-4MD'
    },
    church: {
      id: 'church',
      name: 'Riverside Church',
      kind: 'Church',
      icon: 'church',
      sub: 'Church · Sunday band · drums',
      code: 'RVS-4K2'
    }
  };
  PL.MODES = MODES;
  PL.mode = () => MODES[PL.modeName] || MODES.Church;
})();
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/data.js", error: String((e && e.message) || e) }); }

// ui_kits/ios/ios-frame.jsx
try { (() => {
// @ds-adherence-ignore -- omelette starter scaffold (raw elements/hex/px by design)
// Copied omelette starter. Re-running copy_starter_component with this kind overwrites this file with the latest version (page content is unaffected).

/* BEGIN USAGE */
// iOS.jsx — Simplified iOS 26 (Liquid Glass) device frame
// Based on the iOS 26 UI Kit + Figma status bar spec. No assets, no deps.
// Exports (to window): IOSDevice, IOSStatusBar, IOSNavBar, IOSGlassPill, IOSList, IOSListRow, IOSKeyboard
//
// Usage — wrap your screen content in <IOSDevice> to get the bezel, status bar
// and home indicator (props: title, dark, keyboard):
//
//   <IOSDevice title="Settings">
//     ...your screen content...
//   </IOSDevice>
//   <IOSDevice dark title="Search" keyboard>…</IOSDevice>
/* END USAGE */

// ─────────────────────────────────────────────────────────────
// Status bar
// ─────────────────────────────────────────────────────────────
function IOSStatusBar({
  dark = false,
  time = '9:41'
}) {
  const c = dark ? '#fff' : '#000';
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 154,
      alignItems: 'center',
      justifyContent: 'center',
      padding: '21px 24px 19px',
      boxSizing: 'border-box',
      position: 'relative',
      zIndex: 20,
      width: '100%'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      height: 22,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      paddingTop: 1.5
    }
  }, /*#__PURE__*/React.createElement("span", {
    style: {
      fontFamily: '-apple-system, "SF Pro", system-ui',
      fontWeight: 590,
      fontSize: 17,
      lineHeight: '22px',
      color: c
    }
  }, time)), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      height: 22,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 7,
      paddingTop: 1,
      paddingRight: 1
    }
  }, /*#__PURE__*/React.createElement("svg", {
    width: "19",
    height: "12",
    viewBox: "0 0 19 12"
  }, /*#__PURE__*/React.createElement("rect", {
    x: "0",
    y: "7.5",
    width: "3.2",
    height: "4.5",
    rx: "0.7",
    fill: c
  }), /*#__PURE__*/React.createElement("rect", {
    x: "4.8",
    y: "5",
    width: "3.2",
    height: "7",
    rx: "0.7",
    fill: c
  }), /*#__PURE__*/React.createElement("rect", {
    x: "9.6",
    y: "2.5",
    width: "3.2",
    height: "9.5",
    rx: "0.7",
    fill: c
  }), /*#__PURE__*/React.createElement("rect", {
    x: "14.4",
    y: "0",
    width: "3.2",
    height: "12",
    rx: "0.7",
    fill: c
  })), /*#__PURE__*/React.createElement("svg", {
    width: "17",
    height: "12",
    viewBox: "0 0 17 12"
  }, /*#__PURE__*/React.createElement("path", {
    d: "M8.5 3.2C10.8 3.2 12.9 4.1 14.4 5.6L15.5 4.5C13.7 2.7 11.2 1.5 8.5 1.5C5.8 1.5 3.3 2.7 1.5 4.5L2.6 5.6C4.1 4.1 6.2 3.2 8.5 3.2Z",
    fill: c
  }), /*#__PURE__*/React.createElement("path", {
    d: "M8.5 6.8C9.9 6.8 11.1 7.3 12 8.2L13.1 7.1C11.8 5.9 10.2 5.1 8.5 5.1C6.8 5.1 5.2 5.9 3.9 7.1L5 8.2C5.9 7.3 7.1 6.8 8.5 6.8Z",
    fill: c
  }), /*#__PURE__*/React.createElement("circle", {
    cx: "8.5",
    cy: "10.5",
    r: "1.5",
    fill: c
  })), /*#__PURE__*/React.createElement("svg", {
    width: "27",
    height: "13",
    viewBox: "0 0 27 13"
  }, /*#__PURE__*/React.createElement("rect", {
    x: "0.5",
    y: "0.5",
    width: "23",
    height: "12",
    rx: "3.5",
    stroke: c,
    strokeOpacity: "0.35",
    fill: "none"
  }), /*#__PURE__*/React.createElement("rect", {
    x: "2",
    y: "2",
    width: "20",
    height: "9",
    rx: "2",
    fill: c
  }), /*#__PURE__*/React.createElement("path", {
    d: "M25 4.5V8.5C25.8 8.2 26.5 7.2 26.5 6.5C26.5 5.8 25.8 4.8 25 4.5Z",
    fill: c,
    fillOpacity: "0.4"
  }))));
}

// ─────────────────────────────────────────────────────────────
// Liquid glass pill — blur + tint + shine
// ─────────────────────────────────────────────────────────────
function IOSGlassPill({
  children,
  dark = false,
  style = {}
}) {
  return /*#__PURE__*/React.createElement("div", {
    style: {
      height: 44,
      minWidth: 44,
      borderRadius: 9999,
      position: 'relative',
      overflow: 'hidden',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      boxShadow: dark ? '0 2px 6px rgba(0,0,0,0.35), 0 6px 16px rgba(0,0,0,0.2)' : '0 1px 3px rgba(0,0,0,0.07), 0 3px 10px rgba(0,0,0,0.06)',
      ...style
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'absolute',
      inset: 0,
      borderRadius: 9999,
      backdropFilter: 'blur(12px) saturate(180%)',
      WebkitBackdropFilter: 'blur(12px) saturate(180%)',
      background: dark ? 'rgba(120,120,128,0.28)' : 'rgba(255,255,255,0.5)'
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'absolute',
      inset: 0,
      borderRadius: 9999,
      boxShadow: dark ? 'inset 1.5px 1.5px 1px rgba(255,255,255,0.15), inset -1px -1px 1px rgba(255,255,255,0.08)' : 'inset 1.5px 1.5px 1px rgba(255,255,255,0.7), inset -1px -1px 1px rgba(255,255,255,0.4)',
      border: dark ? '0.5px solid rgba(255,255,255,0.15)' : '0.5px solid rgba(0,0,0,0.06)'
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'relative',
      zIndex: 1,
      display: 'flex',
      alignItems: 'center',
      padding: '0 4px'
    }
  }, children));
}

// ─────────────────────────────────────────────────────────────
// Navigation bar — glass pills + large title
// ─────────────────────────────────────────────────────────────
function IOSNavBar({
  title = 'Title',
  dark = false,
  trailingIcon = true
}) {
  const muted = dark ? 'rgba(255,255,255,0.6)' : '#404040';
  const text = dark ? '#fff' : '#000';
  const pillIcon = content => /*#__PURE__*/React.createElement(IOSGlassPill, {
    dark: dark
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      width: 36,
      height: 36,
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center'
    }
  }, content));
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 10,
      paddingTop: 62,
      paddingBottom: 10,
      position: 'relative',
      zIndex: 5
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'space-between',
      padding: '0 16px'
    }
  }, pillIcon(/*#__PURE__*/React.createElement("svg", {
    width: "12",
    height: "20",
    viewBox: "0 0 12 20",
    fill: "none",
    style: {
      marginLeft: -1
    }
  }, /*#__PURE__*/React.createElement("path", {
    d: "M10 2L2 10l8 8",
    stroke: muted,
    strokeWidth: "2.5",
    strokeLinecap: "round",
    strokeLinejoin: "round"
  }))), trailingIcon && pillIcon(/*#__PURE__*/React.createElement("svg", {
    width: "22",
    height: "6",
    viewBox: "0 0 22 6"
  }, /*#__PURE__*/React.createElement("circle", {
    cx: "3",
    cy: "3",
    r: "2.5",
    fill: muted
  }), /*#__PURE__*/React.createElement("circle", {
    cx: "11",
    cy: "3",
    r: "2.5",
    fill: muted
  }), /*#__PURE__*/React.createElement("circle", {
    cx: "19",
    cy: "3",
    r: "2.5",
    fill: muted
  })))), /*#__PURE__*/React.createElement("div", {
    style: {
      padding: '0 16px',
      fontFamily: '-apple-system, system-ui',
      fontSize: 34,
      fontWeight: 700,
      lineHeight: '41px',
      color: text,
      letterSpacing: 0.4
    }
  }, title));
}

// ─────────────────────────────────────────────────────────────
// Grouped list (inset card, r:26) + row (52px)
// ─────────────────────────────────────────────────────────────
function IOSListRow({
  title,
  detail,
  icon,
  chevron = true,
  isLast = false,
  dark = false
}) {
  const text = dark ? '#fff' : '#000';
  const sec = dark ? 'rgba(235,235,245,0.6)' : 'rgba(60,60,67,0.6)';
  const ter = dark ? 'rgba(235,235,245,0.3)' : 'rgba(60,60,67,0.3)';
  const sep = dark ? 'rgba(84,84,88,0.65)' : 'rgba(60,60,67,0.12)';
  return /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      alignItems: 'center',
      minHeight: 52,
      padding: '0 16px',
      position: 'relative',
      fontFamily: '-apple-system, system-ui',
      fontSize: 17,
      letterSpacing: -0.43
    }
  }, icon && /*#__PURE__*/React.createElement("div", {
    style: {
      width: 30,
      height: 30,
      borderRadius: 7,
      background: icon,
      marginRight: 12,
      flexShrink: 0
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      color: text
    }
  }, title), detail && /*#__PURE__*/React.createElement("span", {
    style: {
      color: sec,
      marginRight: 6
    }
  }, detail), chevron && /*#__PURE__*/React.createElement("svg", {
    width: "8",
    height: "14",
    viewBox: "0 0 8 14",
    style: {
      flexShrink: 0
    }
  }, /*#__PURE__*/React.createElement("path", {
    d: "M1 1l6 6-6 6",
    stroke: ter,
    strokeWidth: "2",
    fill: "none",
    strokeLinecap: "round",
    strokeLinejoin: "round"
  })), !isLast && /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'absolute',
      bottom: 0,
      right: 0,
      left: icon ? 58 : 16,
      height: 0.5,
      background: sep
    }
  }));
}
function IOSList({
  header,
  children,
  dark = false
}) {
  const hc = dark ? 'rgba(235,235,245,0.6)' : 'rgba(60,60,67,0.6)';
  const bg = dark ? '#1C1C1E' : '#fff';
  return /*#__PURE__*/React.createElement("div", null, header && /*#__PURE__*/React.createElement("div", {
    style: {
      fontFamily: '-apple-system, system-ui',
      fontSize: 13,
      color: hc,
      textTransform: 'uppercase',
      padding: '8px 36px 6px',
      letterSpacing: -0.08
    }
  }, header), /*#__PURE__*/React.createElement("div", {
    style: {
      background: bg,
      borderRadius: 26,
      margin: '0 16px',
      overflow: 'hidden'
    }
  }, children));
}

// ─────────────────────────────────────────────────────────────
// Device frame
// ─────────────────────────────────────────────────────────────
function IOSDevice({
  children,
  width = 402,
  height = 874,
  dark = false,
  title,
  keyboard = false
}) {
  return (
    /*#__PURE__*/
    // data-om-starter: inert presence marker — Claude Design's starter-usage
    // probe reads it; it renders nothing. Keep it on this root element.
    React.createElement("div", {
      "data-om-starter": "ios-frame",
      style: {
        width,
        height,
        borderRadius: 48,
        overflow: 'hidden',
        position: 'relative',
        background: dark ? '#000' : '#F2F2F7',
        boxShadow: '0 40px 80px rgba(0,0,0,0.18), 0 0 0 1px rgba(0,0,0,0.12)',
        fontFamily: '-apple-system, system-ui, sans-serif',
        WebkitFontSmoothing: 'antialiased'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        top: 11,
        left: '50%',
        transform: 'translateX(-50%)',
        width: 126,
        height: 37,
        borderRadius: 24,
        background: '#000',
        zIndex: 50
      }
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        top: 0,
        left: 0,
        right: 0,
        zIndex: 10
      }
    }, /*#__PURE__*/React.createElement(IOSStatusBar, {
      dark: dark
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        height: '100%',
        display: 'flex',
        flexDirection: 'column'
      }
    }, title !== undefined && /*#__PURE__*/React.createElement(IOSNavBar, {
      title: title,
      dark: dark
    }), /*#__PURE__*/React.createElement("div", {
      style: {
        flex: 1,
        overflow: 'auto'
      }
    }, children), keyboard && /*#__PURE__*/React.createElement(IOSKeyboard, {
      dark: dark
    })), /*#__PURE__*/React.createElement("div", {
      style: {
        position: 'absolute',
        bottom: 0,
        left: 0,
        right: 0,
        zIndex: 60,
        height: 34,
        display: 'flex',
        justifyContent: 'center',
        alignItems: 'flex-end',
        paddingBottom: 8,
        pointerEvents: 'none'
      }
    }, /*#__PURE__*/React.createElement("div", {
      style: {
        width: 139,
        height: 5,
        borderRadius: 100,
        background: dark ? 'rgba(255,255,255,0.7)' : 'rgba(0,0,0,0.25)'
      }
    })))
  );
}

// ─────────────────────────────────────────────────────────────
// Keyboard — iOS 26 liquid glass
// ─────────────────────────────────────────────────────────────
function IOSKeyboard({
  dark = false
}) {
  const glyph = dark ? 'rgba(255,255,255,0.7)' : '#595959';
  const sugg = dark ? 'rgba(255,255,255,0.6)' : '#333';
  const keyBg = dark ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.85)';

  // special-key icons
  const icons = {
    shift: /*#__PURE__*/React.createElement("svg", {
      width: "19",
      height: "17",
      viewBox: "0 0 19 17"
    }, /*#__PURE__*/React.createElement("path", {
      d: "M9.5 1L1 9.5h4.5V16h8V9.5H18L9.5 1z",
      fill: glyph
    })),
    del: /*#__PURE__*/React.createElement("svg", {
      width: "23",
      height: "17",
      viewBox: "0 0 23 17"
    }, /*#__PURE__*/React.createElement("path", {
      d: "M7 1h13a2 2 0 012 2v11a2 2 0 01-2 2H7l-6-7.5L7 1z",
      fill: "none",
      stroke: glyph,
      strokeWidth: "1.6",
      strokeLinejoin: "round"
    }), /*#__PURE__*/React.createElement("path", {
      d: "M10 5l7 7M17 5l-7 7",
      stroke: glyph,
      strokeWidth: "1.6",
      strokeLinecap: "round"
    })),
    ret: /*#__PURE__*/React.createElement("svg", {
      width: "20",
      height: "14",
      viewBox: "0 0 20 14"
    }, /*#__PURE__*/React.createElement("path", {
      d: "M18 1v6H4m0 0l4-4M4 7l4 4",
      fill: "none",
      stroke: "#fff",
      strokeWidth: "1.8",
      strokeLinecap: "round",
      strokeLinejoin: "round"
    }))
  };
  const key = (content, {
    w,
    flex,
    ret,
    fs = 25,
    k
  } = {}) => /*#__PURE__*/React.createElement("div", {
    key: k,
    style: {
      height: 42,
      borderRadius: 8.5,
      flex: flex ? 1 : undefined,
      width: w,
      minWidth: 0,
      background: ret ? '#08f' : keyBg,
      boxShadow: '0 1px 0 rgba(0,0,0,0.075)',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      fontFamily: '-apple-system, "SF Compact", system-ui',
      fontSize: fs,
      fontWeight: 458,
      color: ret ? '#fff' : glyph
    }
  }, content);
  const row = (keys, pad = 0) => /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 6.5,
      justifyContent: 'center',
      padding: `0 ${pad}px`
    }
  }, keys.map(l => key(l, {
    flex: true,
    k: l
  })));
  return /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'relative',
      zIndex: 15,
      borderRadius: 27,
      overflow: 'hidden',
      padding: '11px 0 2px',
      display: 'flex',
      flexDirection: 'column',
      alignItems: 'center',
      boxShadow: dark ? '0 -2px 20px rgba(0,0,0,0.09)' : '0 -1px 6px rgba(0,0,0,0.018), 0 -3px 20px rgba(0,0,0,0.012)'
    }
  }, /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'absolute',
      inset: 0,
      borderRadius: 27,
      backdropFilter: 'blur(12px) saturate(180%)',
      WebkitBackdropFilter: 'blur(12px) saturate(180%)',
      background: dark ? 'rgba(120,120,128,0.14)' : 'rgba(255,255,255,0.25)'
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      position: 'absolute',
      inset: 0,
      borderRadius: 27,
      boxShadow: dark ? 'inset 1.5px 1.5px 1px rgba(255,255,255,0.15)' : 'inset 1.5px 1.5px 1px rgba(255,255,255,0.7), inset -1px -1px 1px rgba(255,255,255,0.4)',
      border: dark ? '0.5px solid rgba(255,255,255,0.15)' : '0.5px solid rgba(0,0,0,0.06)',
      pointerEvents: 'none'
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 20,
      alignItems: 'center',
      padding: '8px 22px 13px',
      width: '100%',
      boxSizing: 'border-box',
      position: 'relative'
    }
  }, ['"The"', 'the', 'to'].map((w, i) => /*#__PURE__*/React.createElement(React.Fragment, {
    key: i
  }, i > 0 && /*#__PURE__*/React.createElement("div", {
    style: {
      width: 1,
      height: 25,
      background: '#ccc',
      opacity: 0.3
    }
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      flex: 1,
      textAlign: 'center',
      fontFamily: '-apple-system, system-ui',
      fontSize: 17,
      color: sugg,
      letterSpacing: -0.43,
      lineHeight: '22px'
    }
  }, w)))), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      flexDirection: 'column',
      gap: 13,
      padding: '0 6.5px',
      width: '100%',
      boxSizing: 'border-box',
      position: 'relative'
    }
  }, row(['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p']), row(['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'], 20), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 14.25,
      alignItems: 'center'
    }
  }, key(icons.shift, {
    w: 45,
    k: 'shift'
  }), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 6.5,
      flex: 1
    }
  }, ['z', 'x', 'c', 'v', 'b', 'n', 'm'].map(l => key(l, {
    flex: true,
    k: l
  }))), key(icons.del, {
    w: 45,
    k: 'del'
  })), /*#__PURE__*/React.createElement("div", {
    style: {
      display: 'flex',
      gap: 6,
      alignItems: 'center'
    }
  }, key('ABC', {
    w: 92.25,
    fs: 18,
    k: 'abc'
  }), key('', {
    flex: true,
    k: 'space'
  }), key(icons.ret, {
    w: 92.25,
    ret: true,
    k: 'ret'
  }))), /*#__PURE__*/React.createElement("div", {
    style: {
      height: 56,
      width: '100%',
      position: 'relative'
    }
  }));
}
Object.assign(window, {
  IOSDevice,
  IOSStatusBar,
  IOSNavBar,
  IOSGlassPill,
  IOSList,
  IOSListRow,
  IOSKeyboard
});
})(); } catch (e) { __ds_ns.__errors.push({ path: "ui_kits/ios/ios-frame.jsx", error: String((e && e.message) || e) }); }

__ds_ns.Avatar = __ds_scope.Avatar;

__ds_ns.Badge = __ds_scope.Badge;

__ds_ns.Button = __ds_scope.Button;

__ds_ns.Card = __ds_scope.Card;

__ds_ns.Icon = __ds_scope.Icon;

__ds_ns.IconButton = __ds_scope.IconButton;

__ds_ns.PostCard = __ds_scope.PostCard;

__ds_ns.Banner = __ds_scope.Banner;

__ds_ns.ProgressRing = __ds_scope.ProgressRing;

__ds_ns.SearchField = __ds_scope.SearchField;

__ds_ns.SegmentedControl = __ds_scope.SegmentedControl;

__ds_ns.Stepper = __ds_scope.Stepper;

__ds_ns.Switch = __ds_scope.Switch;

__ds_ns.TextField = __ds_scope.TextField;

__ds_ns.ChoiceCard = __ds_scope.ChoiceCard;

__ds_ns.DateRow = __ds_scope.DateRow;

__ds_ns.FreeSongsMeter = __ds_scope.FreeSongsMeter;

__ds_ns.GroupChips = __ds_scope.GroupChips;

__ds_ns.GroupTag = __ds_scope.GroupTag;

__ds_ns.LeaveSheet = __ds_scope.LeaveSheet;

__ds_ns.PlusSheet = __ds_scope.PlusSheet;

__ds_ns.SetHeader = __ds_scope.SetHeader;

__ds_ns.ListGroup = __ds_scope.ListGroup;

__ds_ns.ListRow = __ds_scope.ListRow;

__ds_ns.SongRow = __ds_scope.SongRow;

__ds_ns.BeatLights = __ds_scope.BeatLights;

__ds_ns.ChordChart = __ds_scope.ChordChart;

__ds_ns.ChordDiagram = __ds_scope.ChordDiagram;

__ds_ns.KeyPicker = __ds_scope.KeyPicker;

__ds_ns.MetronomeBar = __ds_scope.MetronomeBar;

__ds_ns.ReadyCheck = __ds_scope.ReadyCheck;

__ds_ns.TempoPanel = __ds_scope.TempoPanel;

__ds_ns.NavBar = __ds_scope.NavBar;

__ds_ns.Sheet = __ds_scope.Sheet;

__ds_ns.TabBar = __ds_scope.TabBar;

})();
