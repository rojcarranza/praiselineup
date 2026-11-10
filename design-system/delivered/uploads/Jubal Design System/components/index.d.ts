// Jubal design system: component props. Documentation for readers; not type-checked.
import * as React from 'react';

// ---- Avatar
/** Initials avatar for team members; tint is derived from the name. */
export interface AvatarProps {
  name: string;
  /** Diameter px. Default 32. */
  size?: number;
  /** Shows a green check (song marked ready). */
  ready?: boolean;
  /** White ring, for overlapping stacks. */
  ring?: boolean;
  style?: React.CSSProperties;
}
export function Avatar(props: AvatarProps): JSX.Element;

// ---- Badge
/** Small status capsule: Starter, Offline, Not the team key, Draft, Capo 2. */
export interface BadgeProps {
  tone?: 'neutral' | 'accent' | 'solid' | 'starter' | 'warning' | 'danger';
  /** Optional Lucide icon (12px). */
  icon?: string;
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function Badge(props: BadgeProps): JSX.Element;

// ---- Button
/**
 * Capsule button. One filled button per screen; tinted/secondary for the rest.
 */
export interface ButtonProps {
  variant?: 'filled' | 'tinted' | 'secondary' | 'plain' | 'destructive';
  size?: 'sm' | 'md' | 'lg';
  /** Leading Lucide icon name. */
  icon?: string;
  iconRight?: string;
  /** Stretch to container width. */
  full?: boolean;
  disabled?: boolean;
  onClick?: () => void;
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function Button(props: ButtonProps): JSX.Element;

// ---- Card
/** Rounded 20px surface for grouping content on grouped backgrounds. */
export interface CardProps {
  variant?: 'elevated' | 'tint' | 'outline';
  /** Inner padding in px. Default 16. */
  padding?: number | string;
  /** Makes the whole card pressable. */
  onClick?: () => void;
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function Card(props: CardProps): JSX.Element;

// ---- Icon
/** Lucide glyph (stand-in for SF Symbols), tinted with currentColor via CSS mask. */
export interface IconProps {
  /** Lucide icon name, kebab-case, e.g. "music", "check", "chevron-right". */
  name: string;
  /** Pixel size. Default 20. */
  size?: number;
  /** Any CSS color or token, default currentColor. */
  color?: string;
  /** Accessible label; omit for decorative icons. */
  label?: string;
  style?: React.CSSProperties;
}
export function Icon(props: IconProps): JSX.Element;

// ---- IconButton
/** Circular icon-only button for nav bars, toolbars and stage controls. */
export interface IconButtonProps {
  /** Lucide icon name. */
  icon: string;
  variant?: 'plain' | 'tinted' | 'filled' | 'secondary' | 'glass';
  /** Diameter in px. 32, 44 (default) or 64 for stage mode. */
  size?: number;
  /** Required accessible label (VoiceOver). */
  label: string;
  /** Toggle-on state, renders filled accent. */
  active?: boolean;
  disabled?: boolean;
  onClick?: () => void;
  style?: React.CSSProperties;
}
export function IconButton(props: IconButtonProps): JSX.Element;

// ---- PostCard
/**
 * Team-only feed post: announcement, devotion or prayer request, with a "praying" reaction.
 */
export interface PostCardProps {
  type?: 'announcement' | 'devotion' | 'prayer' | 'note';
  author: string;
  /** e.g. "Leader", "Vocals". */
  role?: string;
  /** Relative time, e.g. "2h". */
  time?: string;
  title?: string;
  /** Scripture or quote, set in italic Newsreader. */
  verse?: string;
  body?: string;
  /** Count of teammates praying. */
  praying?: number;
  /** Current user tapped Pray. */
  prayed?: boolean;
  onPray?: () => void;
  /** Expiry line for prayer requests, e.g. "Expires 26 Nov". */
  expires?: string;
  /** Pinned announcement (gold outline). */
  pinned?: boolean;
  /** Report / block menu; pass null to hide. */
  onMenu?: (() => void) | null;
}
export function PostCard(props: PostCardProps): JSX.Element;

// ---- Banner
/** Inline message strip: leader announcement, app info, offline notice. Never blocks. */
export interface BannerProps {
  /** scheduled / unscheduled: shown on This Sunday when there is no announcement. */
  tone?: 'announcement' | 'info' | 'offline' | 'scheduled' | 'unscheduled' | 'danger';
  /** Override the default Lucide icon. */
  icon?: string;
  title?: React.ReactNode;
  children?: React.ReactNode;
  onClose?: () => void;
  action?: React.ReactNode;
}
export function Banner(props: BannerProps): JSX.Element;

// ---- ProgressRing
/** Ring showing how many songs (or members) are ready. */
export interface ProgressRingProps {
  value: number;
  total: number;
  /** Diameter px. Default 44. */
  size?: number;
  stroke?: number;
  label?: string;
  /** Center content; defaults to "value/total". */
  children?: React.ReactNode;
}
export function ProgressRing(props: ProgressRingProps): JSX.Element;

// ---- SearchField
/** iOS search field (sunken, magnifier, clear button). */
export interface SearchFieldProps {
  value?: string;
  onChange?: (value: string) => void;
  placeholder?: string;
}
export function SearchField(props: SearchFieldProps): JSX.Element;

// ---- SegmentedControl
/** iOS segmented control for 2–4 mutually exclusive choices. */
export interface SegmentedOption { value: string; label: string; }
export interface SegmentedControlProps {
  options: Array<string | SegmentedOption>;
  value: string;
  onChange?: (value: string) => void;
  size?: 'sm' | 'md';
  /** Stretch segments to fill width. Default true. */
  full?: boolean;
}
export function SegmentedControl(props: SegmentedControlProps): JSX.Element;

// ---- Stepper
/** Minus / value / plus control for tempo, capo, semitones, text size. */
export interface StepperProps {
  value: number | string;
  /** Small unit after the value, e.g. "BPM". */
  unit?: string;
  /** Caption below the value. */
  caption?: string;
  onDecrement?: () => void;
  onIncrement?: () => void;
  min?: number;
  max?: number;
  /** Button diameter. Default 36. */
  size?: number;
}
export function Stepper(props: StepperProps): JSX.Element;

// ---- Switch
/** iOS-style on/off switch, evergreen when on. */
export interface SwitchProps {
  checked: boolean;
  onChange?: (next: boolean) => void;
  disabled?: boolean;
  label?: string;
}
export function Switch(props: SwitchProps): JSX.Element;

// ---- TextField
/** Labelled text input; multiline + mono for the ChordPro editor. */
export interface TextFieldProps {
  label?: string;
  value?: string;
  placeholder?: string;
  onChange?: (value: string) => void;
  helper?: string;
  error?: string;
  /** Monospace text (ChordPro, codes). */
  mono?: boolean;
  multiline?: boolean;
  rows?: number;
  style?: React.CSSProperties;
}
export function TextField(props: TextFieldProps): JSX.Element;

// ---- ChoiceCard
/**
 * Large tappable choice on How will you play? (screen 2) and Groups (32): icon tile, display-type title, one-line subtitle.
 */
export interface ChoiceCardProps {
  /** Lucide icon name */
  icon: string;
  title: React.ReactNode;
  subtitle?: React.ReactNode;
  selected?: boolean;
  onClick?: () => void;
  /** 'chevron' navigates, 'radio' picks; or any node */
  accessory?: 'chevron' | 'radio' | React.ReactNode;
}
export function ChoiceCard(props: ChoiceCardProps): JSX.Element;

// ---- DateRow
/** One coming date in Lineup (27) and Schedule (20): weekday + day tile, title, kind (Gig, Rehearsal, Service), subtitle and a group tag. Use inside ListGroup. */
export interface DateRowProps {
  /** "Fri" */
  weekday: string;
  /** "6" */
  day: string | number;
  title: React.ReactNode;
  subtitle?: React.ReactNode;
  /** "Gig", "Rehearsal", "Service" */
  kind?: string;
  group?: 'church' | 'band' | 'mine' | null;
  groupName?: React.ReactNode;
  /** Fills the date tile: the next date */
  highlight?: boolean;
  onClick?: () => void;
  last?: boolean;
}
export function DateRow(props: DateRowProps): JSX.Element;

// ---- FreeSongsMeter
/** "8 of 30 free songs" bar for Practice (25), Library and Add song. Turns gold at 30 of 30; `plus` shows the Plus capsule instead. */
export interface FreeSongsMeterProps {
  used?: number;
  total?: number;
  plus?: boolean;
  onPlus?: () => void;
}
export function FreeSongsMeter(props: FreeSongsMeterProps): JSX.Element;

// ---- GroupChips
/** Horizontal, scrolling pick-one chips: Library filter (All, Mine, each group, Starter) and the Add to chooser in Add song. */
export interface GroupChipsProps {
  options: Array<string | { value: string; label: React.ReactNode }>;
  value?: string;
  onChange?: (value: string) => void;
  /** Accessible name, e.g. "Add to" */
  label?: string;
}
export function GroupChips(props: GroupChipsProps): JSX.Element;

// ---- GroupTag
/** Outlined capsule naming whose a song or date is: Church (green), Band (gold), Mine / Starter (neutral). */
export interface GroupTagProps {
  kind?: 'church' | 'band' | 'mine' | 'starter';
  /** Defaults to the kind's word; pass a group name ("The Wanderers") to override */
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function GroupTag(props: GroupTagProps): JSX.Element;

// ---- LeaveSheet
/** Leave a group sheet (33): what stays and what leaves, then a destructive Leave. An only leader is asked to hand over first. */
export interface LeaveSheetProps {
  open: boolean;
  onClose?: () => void;
  groupName?: string;
  onlyLeader?: boolean;
  onLeave?: () => void;
  onHandOver?: () => void;
}
export function LeaveSheet(props: LeaveSheetProps): JSX.Element | null;

// ---- PlusSheet
/** Plus purchase sheet (34): what Plus adds, the one-time price, Buy and Restore. */
export interface PlusSheetProps {
  open: boolean;
  onClose?: () => void;
  state?: 'idle' | 'buying' | 'bought' | 'restore-none';
  onBuy?: () => void;
  onRestore?: () => void;
}
export function PlusSheet(props: PlusSheetProps): JSX.Element | null;

// ---- SetHeader
/** "Set 1 · 5 songs" above a set's songs (7, 26), or with `stage` the stage mode marker "Set 1 · Song 1 of 5" (9). Without `set` it reads "Setlist · 5 songs". */
export interface SetHeaderProps {
  set?: number | null;
  count?: number;
  /** "about 45 min" */
  duration?: string;
  stage?: boolean;
  song?: number;
  of?: number;
  style?: React.CSSProperties;
}
export function SetHeader(props: SetHeaderProps): JSX.Element;

// ---- ListGroup
/** Inset grouped list container (iOS Settings style). Children are ListRow / SongRow. */
export interface ListGroupProps {
  header?: React.ReactNode;
  footer?: React.ReactNode;
  /** Apply screen margins. Default true. */
  inset?: boolean;
  children?: React.ReactNode;
}
export function ListGroup(props: ListGroupProps): JSX.Element;

// ---- ListRow
/** One row in a ListGroup: optional icon tile, title, subtitle, detail and accessory. */
export interface ListRowProps {
  /** Lucide icon shown in a 30px rounded tile. */
  icon?: string;
  /** Tile background. Default var(--accent). */
  iconBg?: string;
  title: React.ReactNode;
  subtitle?: React.ReactNode;
  /** Right-aligned value text. */
  detail?: React.ReactNode;
  /** 'chevron' | 'check' | any node (e.g. <Switch/>). */
  accessory?: 'chevron' | 'check' | React.ReactNode;
  onClick?: () => void;
  destructive?: boolean;
  /** Set by ListGroup to hide the last separator. */
  last?: boolean;
  children?: React.ReactNode;
}
export function ListRow(props: ListRowProps): JSX.Element;

// ---- SongRow
/**
 * Song in a lineup or library list: title, artist · time · tempo, key chip, ready mark.
 */
export interface SongRowProps {
  /** Position in the lineup (1-based). Omit in the library. */
  index?: number;
  title: string;
  artist?: string;
  /** Display key, e.g. "D", "B♭". */
  keyName?: string;
  tempo?: number;
  /** Time signature, e.g. "3/4". */
  time?: string;
  /** Public-domain starter hymn. */
  starter?: boolean;
  /** true/false shows a ready circle; undefined hides it. */
  ready?: boolean;
  /** Personal key differs from the team key (gold chip). */
  notTeamKey?: boolean;
  onClick?: () => void;
  last?: boolean;
  trailing?: React.ReactNode;
}
export function SongRow(props: SongRowProps): JSX.Element;

// ---- BeatLights
/** Visual click: one light per beat, beat 1 is a wider gold capsule. */
export interface BeatLightsProps {
  /** Beats per bar (3 for 3/4). */
  beats?: number;
  /** Lit beat, 0-based; -1 = stopped. */
  current?: number;
  /** Dot size px. Default 10. */
  size?: number;
}
export function BeatLights(props: BeatLightsProps): JSX.Element;

// ---- ChordChart
/** A ChordPro line: "A[G]mazing [G7]grace", optionally with a note. */
export type ChartLine = string | { text: string; note?: string };
export interface ChartSection {
  /** "Verse 1", "Chorus". */
  label?: string;
  lines?: ChartLine[];
  /** Section-level note shown beside the label. */
  note?: string;
  /** Render as a one-line "Chorus again" reference instead of lines. */
  repeat?: string;
}
/**
 * Chords-over-lyrics chart. Chords transpose/capo on the fly, sit above their syllable in evergreen bold.
 */
export interface ChordChartProps {
  sections: ChartSection[];
  /** Semitones from the written key. */
  transpose?: number;
  /** Capo fret 0–11; chords show the shapes to play. */
  capo?: number;
  /** Spell with flats (true for F, B♭, E♭, A♭, D♭ keys). */
  flats?: boolean;
  /** Hide every chord (vocalists). */
  lyricsOnly?: boolean;
  /** Show gold notes. Default true. */
  showNotes?: boolean;
  /** Lyric font size px. Default 18; stage 26. */
  size?: number;
  /** 1 or 2 columns; sections never split. */
  columns?: number;
  onChordTap?: (chord: string) => void;
  onLineTap?: (section: number, line: number) => void;
  /** Credit lines printed at the end (writers, copyright, CCLI). */
  credits?: string[];
  style?: React.CSSProperties;
}
export function ChordChart(props: ChordChartProps): JSX.Element;

// ---- ChordDiagram
/** Guitar chord diagram: 6 strings low→high, open/muted markers, finger numbers, barre. */
export interface ChordDiagramProps {
  /** Chord name shown above, e.g. "C". */
  name: string;
  /** Fret per string, low E → high E; 'x' = muted, 0 = open. */
  frets: Array<number | 'x'>;
  /** Finger number per string (0 = none). */
  fingers?: number[];
  /** First fret shown. Default 1 (draws the nut). */
  baseFret?: number;
  barre?: { fret: number; from: number; to: number };
  /** Width px. Default 120. */
  width?: number;
  showName?: boolean;
}
export function ChordDiagram(props: ChordDiagramProps): JSX.Element;

// ---- KeyPicker
/** 12-key grid with the original key marked, semitone steps and Back to original. */
export interface KeyPickerProps {
  /** Current key, one of C D♭ D E♭ E F F♯ G A♭ A B♭ B. */
  value: string;
  /** The song's written key. */
  original: string;
  onChange?: (key: string) => void;
}
export function KeyPicker(props: KeyPickerProps): JSX.Element;

// ---- MetronomeBar
/**
 * Floating metronome bar shown over a chart while the click plays.
 */
export interface MetronomeBarProps {
  bpm?: number;
  /** Team tempo; when different from bpm the bar says "Practising at 60, team tempo 72". */
  teamBpm?: number;
  /** Time signature, e.g. "3/4". */
  time?: string;
  playing?: boolean;
  /** Current beat, 0-based. */
  beat?: number;
  countIn?: boolean;
  onToggle?: () => void;
  onTempo?: (bpm: number) => void;
  onTap?: () => void;
  autoScroll?: boolean;
  onAutoScroll?: () => void;
}
export function MetronomeBar(props: MetronomeBarProps): JSX.Element;

// ---- ReadyCheck
/** Personal "I'm ready" toggle for a lineup song. A check, not a score. */
export interface ReadyCheckProps {
  ready?: boolean;
  onToggle?: (next: boolean) => void;
  /** Show "Mark ready" / "Ready" text. Default true. */
  label?: boolean;
  size?: 'md' | 'lg';
}
export function ReadyCheck(props: ReadyCheckProps): JSX.Element;

// ---- TempoPanel
/** Drummer's tempo panel: wide beat cells (beat 1 gold), big BPM, tempo name, time/subdivision/count-in chips, start/stop, tap, prev/next song. */
export interface TempoPanelProps {
  /** Song title shown at the top. */
  title?: string;
  /** Groove/feel line, e.g. "Straight 8ths · brushes verse 1". */
  feel?: string;
  bpm?: number;
  /** Team tempo; a different bpm shows gold "Team tempo" chip and reset/save buttons. */
  teamBpm?: number;
  /** Time signature, e.g. "6/8". */
  time?: string;
  /** e.g. "8ths", "16ths", "Triplets". */
  subdivision?: string;
  /** Count-in bars (1 or 2). */
  countIn?: number;
  playing?: boolean;
  /** Current beat, 0-based. */
  beat?: number;
  /** 'md' for practice; 'lg' for stage mode / iPad. */
  size?: 'md' | 'lg';
  /** Hide tempo editing (stage mode safety). */
  locked?: boolean;
  onToggle?: () => void;
  onTempo?: (bpm: number) => void;
  onTap?: () => void;
  /** Pass null to show a disabled button, undefined to hide. */
  onPrev?: (() => void) | null;
  onNext?: (() => void) | null;
  /** "Come Thou Fount · 90 · 3/4". */
  nextLabel?: string;
  /** Leader only: save the personal tempo as the team tempo. */
  onSaveTeam?: () => void;
  /** Node rendered at top right (e.g. icon buttons). */
  accessory?: React.ReactNode;
  style?: React.CSSProperties;
}
export function TempoPanel(props: TempoPanelProps): JSX.Element;
export function tempoName(bpm: number): string;

// ---- NavBar
/** Top bar: back button, leading/trailing actions, and a large Newsreader title. */
export interface NavBarProps {
  title: React.ReactNode;
  /** Small green overline above the large title, e.g. "Sunday 1 November". */
  eyebrow?: React.ReactNode;
  /** Large title (default) or compact centered title. */
  large?: boolean;
  backLabel?: string;
  onBack?: () => void;
  leading?: React.ReactNode;
  trailing?: React.ReactNode;
  /** Top padding for the status bar (54 on iPhone). */
  safeTop?: number;
  /** Rendered under the title (e.g. SearchField). */
  children?: React.ReactNode;
}
export function NavBar(props: NavBarProps): JSX.Element;

// ---- Sheet
/** Bottom sheet that slides over its positioned parent (key picker, chord diagram, display options). */
export interface SheetProps {
  open: boolean;
  title?: React.ReactNode;
  onClose?: () => void;
  /** 'auto' fits content; 'medium' 55%; 'large' 92%. */
  detent?: 'auto' | 'medium' | 'large';
  footer?: React.ReactNode;
  children?: React.ReactNode;
}
export function Sheet(props: SheetProps): JSX.Element | null;

// ---- TabBar
/** Floating glass capsule tab bar (iPhone). */
export interface TabItem { id: string; label: string; /** Lucide icon */ icon: string; badge?: number; }
export interface TabBarProps {
  tabs: TabItem[];
  active: string;
  onChange?: (id: string) => void;
  style?: React.CSSProperties;
}
export function TabBar(props: TabBarProps): JSX.Element;
