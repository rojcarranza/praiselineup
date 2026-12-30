import Rules.R31.Lemmas

/-!
# R31

A song keeps its title, writers, copyright line and CCLI song number (`docs/PRD.md`, 6.6 rule 28).

A song holds its credits twice: the lines printed under its chart, and the chart's own `{artist}`, `{composer}`, `{lyricist}`, `{copyright}` and
`{ccli}` lines. The server keeps the chart and one field each for the writers, the copyright line and the number, so whatever the chart does not
name is lost on every phone that reads the song back. `R31/Design.lean` is a design of one song: how a file is taken in, how its two places are
made to agree, a save and the read of the server's answer, the song editor, an older version put back, a song opened again from the phone's file,
and two songs combined. `proofs/cases/R31.sh` answers the same cases with the app's own code.

The theorem at the end says six things:

1. Every writer and copyright line of a chart is read, however many name one and whether or not they are written `{meta: ...}`, and what is
   written into a chart is read back the same.
2. A song made from any printed lines and any chart prints every credit either of them gives.
3. Whatever a song in the library prints is named by its chart.
4. Over any run of saves, reads, edits, older versions and openings, from any song in the library, the title and each credit the person did not
   change are still there.
5. A title or credit the person does change, in the editor or by putting back a chart that names it, is what they gave, and the credit is
   printed.
6. A song combined from two prints every credit of both.

A credit is there when some printed line has its words, with the part the person had ("Music:", "Words:") when the song said one; a dot, a bar
or a comma parts two names, and how two lines are joined into one is not held. Four kinds of line name no credit: the church's own licence line,
"Copyright not stated", the line that says which songs a song was combined from, and a number line with no number in it. A song has one number:
a chart with two `{ccli}` lines gives the last one, and a line that says more than a number gives its first run of digits.
-/

/-! ## What holds of every song -/

theorem digits_tidy {d : Text} (h : ∀ c ∈ d, c.isDigit = true) : trim d = d :=
  trim_of_tidy ⟨fun c hc => digit_not_space (h c (List.mem_of_head? hc)), fun c hc => digit_not_space (h c (List.mem_of_getLast? hc))⟩

theorem plain_number {c : Chart} {n : Text} (h : c.plain.number = some n) : (∀ c ∈ n, c.isDigit = true) ∧ n ≠ [] := by
  simp only [Chart.plain, Option.filter_eq_some_iff, Option.map_eq_some_iff] at h
  obtain ⟨⟨_, _, rfl⟩, ne⟩ := h
  exact ⟨fun _ => mem_firstNumber, by simpa using ne⟩

theorem plain_clean {c : Chart} (h : ∀ field value, field ≠ .number → c.get field = some value → trim value = value ∧ value ≠ []) :
    c.plain.Clean := by
  intro field value hv
  by_cases n : field = .number
  · subst n
    have := plain_number (c := c) hv
    exact ⟨digits_tidy this.1, this.2⟩
  · refine h field value n ?_
    cases field <;> first | exact hv | exact absurd rfl n

theorem plain_eq {c : Chart} (h : ∀ n, c.number = some n → (∀ c ∈ n, c.isDigit = true) ∧ n ≠ []) : c.plain = c := by
  obtain ⟨a, b, d, e, n⟩ := c
  cases n with
  | none => rfl
  | some n =>
    have := h n rfl
    simp [Chart.plain, firstNumber_of this.1, this.2]

theorem plain_plain (c : Chart) : c.plain.plain = c.plain := plain_eq fun _ => plain_number

theorem mem_numbers {said : Chart} {songbook : Bool} {lines : List Text} {d : Text} (h : d ∈ numbersOf (sorted said songbook lines)) :
    (∀ c ∈ d, c.isDigit = true) ∧ d ≠ [] := by
  obtain ⟨l, h⟩ := mem_numbersOf.1 h
  obtain ⟨_, i, k⟩ := of_mem_sorted lines songbook h
  obtain ⟨_, _, _, e, ne⟩ := numberIn_some (kind_number k)
  exact ⟨fun c hc => mem_digits (e ▸ hc), ne⟩

/-- A text that stands in a line as it is. -/
def Whole (t : Text) : Prop := trim t = t ∧ t ≠ []

theorem joined_whole {sep : Text} {lines : List Text} (h : ∀ l ∈ lines, Whole l) (ne : lines ≠ []) : Whole (joined sep lines) := by
  induction lines with
  | nil => exact absurd rfl ne
  | cons line rest ih =>
    cases rest with
    | nil => exact h line (by simp)
    | cons next rest =>
      have := ih (fun l hl => h l (by simp [List.mem_cons.1 hl])) (by simp)
      have first := h line (by simp)
      exact tidy_join first.1 this.1 first.2 this.2

theorem sorted_whole {said : Chart} {songbook : Bool} {lines : List Text} {l : Text} {kind : Kind}
    (h : (l, kind) ∈ sorted said songbook lines) (ne : kind ≠ .nothing) : Whole l := by
  obtain ⟨t, i, k⟩ := of_mem_sorted lines songbook h
  refine ⟨t, ?_⟩
  rintro rfl
  exact ne (by rw [← k]; simp [kindOf, saysNothing])

theorem tagged_whole {tag v : Text} (ht : ∀ c, tag.head? = some c → isSpace c = false) (nt : tag ≠ []) (hv : Whole v) : Whole (tag ++ v) := by
  refine ⟨trim_of_tidy ⟨fun c hc => ?_, fun c hc => ?_⟩, by simp [nt]⟩
  · refine ht c ?_
    cases tag with
    | nil => exact absurd rfl nt
    | cons d _ => simpa using hc
  · refine (tidy_iff.1 hv.1).2 c ?_
    rwa [List.getLast?_append, List.getLast?_eq_some_getLast hv.2, Option.some_or, ← List.getLast?_eq_some_getLast hv.2] at hc

theorem writerLines_whole {c : Chart} (h : c.Clean) {l : Text} (hl : l ∈ c.writerLines) : Whole l := by
  have := mem_tidied hl
  simp only [List.mem_append, Option.mem_toList, Option.map_eq_some_iff] at this
  rcases this with (⟨v, hv, rfl⟩ | ⟨v, hv, rfl⟩) | hv
  · exact tagged_whole (by intro c hc; have : c = 'M' := by simpa using hc.symm
                           subst this; decide) (by simp) (h .composer v hv)
  · exact tagged_whole (by intro c hc; have : c = 'W' := by simpa using hc.symm
                           subst this; decide) (by simp) (h .lyricist v hv)
  · exact h .artist l hv

section
variable {lines : List Text} {chart : Chart} {songbook : Bool} (h : chart.plain.Clean)
include h

theorem writers_whole {l : Text} (hl : l ∈ (writersOf lines chart songbook).1) : Whole l := by
  rcases mem_settle hl with hl | hl
  · exact sorted_whole (mem_linesOf.1 hl) (by simp)
  · exact writerLines_whole h hl

theorem rights_whole {l : Text} (hl : l ∈ (rightsOf lines chart songbook).1) : Whole l := by
  rcases mem_settle hl with hl | hl
  · rcases List.mem_append.1 hl with hl | hl
    · exact sorted_whole (mem_linesOf.1 hl) (by simp)
    · obtain ⟨d, hd, rfl⟩ := List.mem_map.1 hl
      have := mem_numbers (List.mem_filter.1 hd).1
      exact ⟨numberLine_tidy this.1 this.2, by simp [numberLine, numberTag]⟩
  · exact h .copyright l (Option.mem_toList.1 hl)

omit h in
theorem number_digits {n : Text} (hn : numberOf lines chart songbook = some n) : (∀ c ∈ n, c.isDigit = true) ∧ n ≠ [] := by
  unfold numberOf at hn
  cases hp : chart.plain.number with
  | some m => rw [hp] at hn; obtain rfl : m = n := by simpa using hn
              exact plain_number hp
  | none => rw [hp] at hn; exact mem_numbers (List.mem_of_head? (by simpa using hn))

omit h in
theorem settled_plain : (Credits.settled lines chart songbook).chart.plain = (Credits.settled lines chart songbook).chart :=
  plain_eq fun _ => number_digits

theorem settled_clean : (Credits.settled lines chart songbook).chart.Clean := by
  intro field value hv
  rw [settled_chart] at hv
  cases field with
  | number => have := number_digits hv; exact ⟨digits_tidy this.1, this.2⟩
  | copyright =>
    simp only [Chart.get] at hv
    split at hv
    · exact h .copyright value hv
    · next k => obtain rfl := Option.some.inj hv
                exact joined_whole (fun l hl => rights_whole h hl) (settle_ne (Bool.eq_false_iff.2 k))
  | artist =>
    simp only [Chart.get] at hv
    split at hv
    · exact h .artist value hv
    · next k => obtain rfl := Option.some.inj hv
                exact joined_whole (fun l hl => writers_whole h hl) (settle_ne (Bool.eq_false_iff.2 k))
  | composer => simp only [Chart.get] at hv; split at hv
                · exact h .composer value hv
                · simp at hv
  | lyricist => simp only [Chart.get] at hv; split at hv
                · exact h .lyricist value hv
                · simp at hv

theorem settled_tidy {l : Text} (hl : l ∈ (Credits.settled lines chart songbook).printed) : trim l = l := by
  rw [printed_eq] at hl
  simp only [List.mem_append, List.mem_filter] at hl
  rcases hl with (((((hl | hl) | hl) | hl) | hl) | hl) | hl
  · exact (sorted_whole (mem_linesOf.1 hl) (by simp)).1
  · exact (writers_whole h hl).1
  · exact (rights_whole h hl.1).1
  · split at hl
    · exact (sorted_whole (mem_linesOf.1 (List.mem_of_mem_take hl)) (by simp)).1
    · simp at hl
  · simp only [Option.mem_toList, Option.map_eq_some_iff] at hl
    obtain ⟨n, hn, rfl⟩ := hl
    exact numberLine_tidy (number_digits hn).1 (number_digits hn).2
  · exact (rights_whole h hl.1).1
  · exact (sorted_whole (mem_linesOf.1 hl) (by simp)).1

end

structure Kept (printed : List Text) (chart : Chart) : Prop where
  clean : chart.Clean
  plain : chart.plain = chart
  tidy : ∀ l ∈ printed, trim l = l
  prints : ∀ credit, covers (namesOf printed) (chart.names credit) = true
  named : ∀ l ∈ printed, isCredit l = true → ∃ credit, covers (chart.names credit) (names l) = true

theorem settled_kept {lines : List Text} {chart : Chart} {songbook : Bool} (h : chart.plain.Clean) :
    Kept (Credits.settled lines chart songbook).printed (Credits.settled lines chart songbook).chart :=
  ⟨settled_clean h, settled_plain, fun _ => settled_tidy h, settled_prints lines chart songbook, fun _ => settled_named lines chart songbook⟩

theorem kind_credit {said : Chart} {songbook : Bool} {l : Text} {i : Nat} (tidy : trim l = l) (none : isCredit l = false) :
    kindOf said songbook l i ∈ [.nothing, .church, .notStated, .combined] := by
  simp only [isCredit, tidy, Bool.not_eq_false', Bool.or_eq_true, beq_iff_eq] at none
  unfold kindOf
  by_cases a : saysNothing l = true
  · simp [a]
  · by_cases b : churchTag.isPrefixOf l = true
    · simp [a, b]
    · by_cases s : l = notStated
      · subst s
        simp [show saysNothing notStated = false by decide, show churchTag.isPrefixOf notStated = false by decide,
          show numberIn notStated = Option.none by decide]
      · have c : combinedTag.isPrefixOf l = true := by simpa [a, b, s] using none
        have n : numberIn l = Option.none := by
          refine Option.eq_none_iff_forall_ne_some.2 fun d hd => ?_
          obtain ⟨rest, e, _⟩ := numberIn_some hd
          obtain ⟨more, e'⟩ := List.isPrefixOf_iff_prefix.1 c
          rw [e] at e'
          simp [combinedTag, numberTag] at e'
        simp [a, b, c, n, s]

/-- Lines that name no credit leave the chart as it says. -/
theorem settled_exact {lines : List Text} {chart : Chart} {songbook : Bool} (none : ∀ l ∈ lines, isCredit l = false) :
    (Credits.settled lines chart songbook).chart = chart.plain := by
  have kinds {l : Text} {kind : Kind} (h : (l, kind) ∈ sorted chart.plain songbook lines) :
      kind ∈ [Kind.nothing, .church, .notStated, .combined] := by
    obtain ⟨⟨l', i⟩, hi, e⟩ := List.mem_map.1 h
    simp only [Prod.mk.injEq] at e
    obtain ⟨rfl, rfl⟩ := e
    obtain ⟨_, _, e⟩ := List.mem_zipIdx hi
    simp only [List.getElem_map] at e
    have := none (lines[i - 0]'(by simp_all)) (List.getElem_mem _)
    refine kind_credit (by rw [e, trim_trim]) ?_
    rw [e]; simpa [isCredit, trim_trim] using this
  have w : linesOf .writer (sorted chart.plain songbook lines) = [] :=
    List.eq_nil_iff_forall_not_mem.2 fun l h => by simpa using kinds (mem_linesOf.1 h)
  have r : linesOf .rights (sorted chart.plain songbook lines) = [] :=
    List.eq_nil_iff_forall_not_mem.2 fun l h => by simpa using kinds (mem_linesOf.1 h)
  have n : numbersOf (sorted chart.plain songbook lines) = [] :=
    List.eq_nil_iff_forall_not_mem.2 fun d h => by obtain ⟨l, h⟩ := mem_numbersOf.1 h; simpa using kinds h
  rw [settled_chart]
  simp only [writersOf, rightsOf, numberOf, w, r, n, List.filter_nil, List.map_nil, List.append_nil, settle_nothing, ite_true, List.head?_nil]
  rw [show ∀ number : Option Text, (number <|> Option.none) = number by intro number; cases number <;> rfl]

/-! ## What each step does -/

abbrev Song.Sound (s : Song) : Prop := Kept s.printed s.chart

theorem made_sound {title artist : Text} {lines : List Text} {chart : Chart} {songbook : Bool} (h : chart.plain.Clean) :
    (Song.made title artist lines chart songbook).Sound := settled_kept h

theorem Kept.plainClean {printed : List Text} {chart : Chart} (h : Kept printed chart) : chart.plain.Clean := by rw [h.plain]; exact h.clean

theorem church_none {l : Text} (tidy : trim l = l) (h : churchTag.isPrefixOf l = true) : isCredit l = false := by simp [isCredit, tidy, h]

theorem no_writers {c : Chart} (h : c.writersLine.isSome = false) : c.names .writers = [] := by
  unfold Chart.writersLine at h
  split at h
  · simp at h
  · obtain ⟨a, b, d, e, n⟩ := c
    cases a <;> cases b <;> cases d <;> simp at h
    rfl

theorem typed_whole {t v : Text} (h : typed t = some v) : Whole v := by
  unfold typed at h
  split at h
  · simp at h
  · next ne => obtain rfl := Option.some.inj h; exact ⟨trim_trim t, ne⟩

theorem names_typed (t : Text) : namesOf (typed t).toList = names t := by
  unfold typed
  split
  · next e => rw [← names_trim, e]; rfl
  · simp [namesOf, names_trim]

theorem names_only_artist (artist copyright number : Option Text) :
    Chart.names { artist := artist, copyright := copyright, number := number } .writers = namesOf artist.toList := by
  cases artist with
  | none => rfl
  | some a => exact (names_tidied_one a).trans (namesOf_one a).symm

/-- What the editor's fields become, as a chart. -/
def Song.fields (s : Song) (change : Change) : Chart :=
  let named : Chart :=
    if change.writers.getD s.writersField = s.writersField ∧ s.chart.writersLine.isSome then { s.chart with number := none }
    else { artist := typed (change.writers.getD s.writersField) }
  { named with
    copyright := if change.copyright.getD s.copyrightField = s.copyrightField then s.chart.copyright
      else typed (change.copyright.getD s.copyrightField)
    number := if change.number.getD s.numberField = s.numberField then s.chart.number <|> foundNumber s.printed
      else typed (change.number.getD s.numberField) }

def Song.linesLeft (s : Song) (change : Change) : List Text :=
  if change.writers.getD s.writersField = s.writersField ∧ change.copyright.getD s.copyrightField = s.copyrightField
      ∧ change.number.getD s.numberField = s.numberField then s.printed
  else if s.printed.filter (churchTag.isPrefixOf ·) = [] ∧ change.number.getD s.numberField ≠ [] then ["CCLI Licence 1234567".toList]
  else s.printed.filter (churchTag.isPrefixOf ·)

theorem edited_credits (s : Song) (change : Change) :
    (s.edited change).chart = (Credits.settled (s.linesLeft change) (s.fields change) false).chart
      ∧ (s.edited change).printed = (Credits.settled (s.linesLeft change) (s.fields change) false).printed := ⟨rfl, rfl⟩

theorem fields_clean {s : Song} (h : s.Sound) (change : Change) : (s.fields change).plain.Clean := by
  refine plain_clean fun field value ne hv => ?_
  unfold Song.fields at hv
  cases field with
  | number => exact absurd rfl ne
  | copyright =>
    simp only [Chart.get] at hv
    split at hv
    · exact h.clean .copyright value hv
    · exact typed_whole hv
  | artist => simp only [Chart.get] at hv; split at hv
              · exact h.clean .artist value hv
              · exact typed_whole hv
  | composer => simp only [Chart.get] at hv; split at hv
                · exact h.clean .composer value hv
                · simp at hv
  | lyricist => simp only [Chart.get] at hv; split at hv
                · exact h.clean .lyricist value hv
                · simp at hv

theorem edited_sound {s : Song} (h : s.Sound) (change : Change) : (s.edited change).Sound := settled_kept (fields_clean h change)

theorem fields_keep {s : Song} (h : s.Sound) (change : Change) (credit : Credit) (same : change.of credit = none) :
    covers ((s.fields change).plain.names credit) (s.chart.names credit) = true := by
  cases credit with
  | writers =>
    have same : change.writers = none := same
    cases named : s.chart.writersLine.isSome with
    | false => rw [no_writers named]; exact covers_nil _
    | true =>
      have : (s.fields change).plain.names .writers = s.chart.names .writers := by
        simp only [Song.fields, same, named, Option.getD_none, and_self, ite_true]; rfl
      rw [this]; exact covers_refl _
  | copyright =>
    have same : change.copyright = none := same
    have : (s.fields change).plain.names .copyright = s.chart.names .copyright := by
      simp only [Song.fields, same, Option.getD_none, ite_true]; rfl
    rw [this]; exact covers_refl _
  | number =>
    have same : change.number = none := same
    cases hn : s.chart.number with
    | none => simp [Chart.names, hn, namesOf, covers_nil]
    | some n =>
      have : (s.fields change).plain.names .number = s.chart.plain.names .number := by
        simp only [Song.fields, same, hn, Chart.plain, Chart.names, Option.getD_none, ite_true]; rfl
      rw [this, h.plain]; exact covers_refl _

theorem linesLeft_none {s : Song} (h : s.Sound) {change : Change} {credit : Credit} {t : Text} (ht : change.of credit = some t)
    (ne : t ≠ s.field credit) : ∀ l ∈ s.linesLeft change, isCredit l = false := by
  intro l hl
  unfold Song.linesLeft at hl
  split at hl
  · next all => cases credit <;> simp only [Change.of, Song.field] at ht ne <;> simp [ht, ne] at all
  · split at hl
    · obtain rfl := List.mem_singleton.1 hl; decide
    · obtain ⟨hl, church⟩ := List.mem_filter.1 hl
      exact church_none (h.tidy l hl) church

theorem edited_says {s : Song} (h : s.Sound) {change : Change} {credit : Credit} {t : Text} (ht : change.of credit = some t)
    (ne : t ≠ s.field credit) : (s.edited change).chart.names credit = saying t credit := by
  rw [(edited_credits s change).1, settled_exact (linesLeft_none h ht ne)]
  cases credit with
  | writers =>
    simp only [Change.of, Song.field] at ht ne
    simp only [Song.fields, ht, Option.getD_some, ne, false_and, ite_false]
    exact (names_only_artist _ _ _).trans (names_typed t)
  | copyright =>
    simp only [Change.of, Song.field] at ht ne
    simp only [Song.fields, ht, Option.getD_some, ne, ite_false]
    exact names_typed t
  | number =>
    simp only [Change.of, Song.field] at ht ne
    simp only [Song.fields, ht, Option.getD_some, ne, ite_false, Chart.plain, Chart.names, saying]
    unfold typed
    split
    · next e => rw [← firstNumber_trim, e]; rfl
    · simp only [Option.map_some, firstNumber_trim]
      by_cases e : firstNumber t = []
      · simp [e, namesOf, Option.filter]
      · simp [e, namesOf, Option.filter]

/-- What `withChart` asks for: the new chart's own credits, and the old one's where it names none. -/
def Chart.over (new old : Chart) : Chart :=
  let writers := if new.namesWriters then new else old
  { artist := writers.artist, composer := writers.composer, lyricist := writers.lyricist
    copyright := new.copyright <|> old.copyright, number := new.plain.number <|> old.number }

theorem withChart_eq (s : Song) (new : Chart) : s.withChart new =
    if new.over s.chart.plain = s.chart.plain then { s with chart := s.chart.plain }
    else { s with
      printed := (Credits.settled (linesOf .combined (sorted s.chart.plain false s.printed)
        ++ (linesOf .notStated (sorted s.chart.plain false s.printed)).take 1 ++ linesOf .church (sorted s.chart.plain false s.printed)) (new.over s.chart.plain) false).printed
      chart := (Credits.settled (linesOf .combined (sorted s.chart.plain false s.printed)
        ++ (linesOf .notStated (sorted s.chart.plain false s.printed)).take 1 ++ linesOf .church (sorted s.chart.plain false s.printed)) (new.over s.chart.plain) false).chart } := rfl

theorem over_plain (new : Chart) {old : Chart} (h : old.plain = old) : (new.over old).plain = new.over old := by
  refine plain_eq fun n hn => ?_
  simp only [Chart.over] at hn
  cases hp : new.plain.number with
  | some m => rw [hp] at hn; obtain rfl : m = n := by simpa using hn
              exact plain_number hp
  | none => rw [hp] at hn; rw [← h] at hn; exact plain_number (by simpa using hn)

theorem over_clean {new old : Chart} (hn : new.Clean) (ho : old.Clean) (h : old.plain = old) : (new.over old).Clean := by
  have o : (new.over old).plain.Clean := by
    refine plain_clean fun field value ne hv => ?_
    cases field with
    | number => exact absurd rfl ne
    | copyright =>
      simp only [Chart.over, Chart.get] at hv
      cases hc : new.copyright with
      | some v => rw [hc] at hv; exact hn .copyright value (by simpa [Chart.get, hc] using hv)
      | none => rw [hc] at hv; exact ho .copyright value (by simpa [Chart.get] using hv)
    | artist => simp only [Chart.over, Chart.get] at hv; split at hv
                · exact hn .artist value hv
                · exact ho .artist value hv
    | composer => simp only [Chart.over, Chart.get] at hv; split at hv
                  · exact hn .composer value hv
                  · exact ho .composer value hv
    | lyricist => simp only [Chart.over, Chart.get] at hv; split at hv
                  · exact hn .lyricist value hv
                  · exact ho .lyricist value hv
  rwa [over_plain new h] at o

theorem withChart_chart {s : Song} (h : s.Sound) (new : Chart) : (s.withChart new).chart = new.over s.chart := by
  rw [withChart_eq, h.plain]
  split
  · next e => exact e.symm
  · refine (settled_exact fun l hl => ?_).trans (over_plain new h.plain)
    rcases (by simpa only [List.mem_append] using hl) with (hl | hl) | hl
    · obtain ⟨t, i, k⟩ := of_mem_sorted _ _ (mem_linesOf.1 hl)
      simp [isCredit, t, kind_combined k]
    · obtain ⟨_, i, k⟩ := of_mem_sorted _ _ (mem_linesOf.1 (List.mem_of_mem_take hl))
      rw [kind_notStated k]; decide
    · obtain ⟨t, i, k⟩ := of_mem_sorted _ _ (mem_linesOf.1 hl)
      exact church_none t (kind_church k)

theorem withChart_sound {s : Song} (h : s.Sound) {new : Chart} (hn : new.Clean) : (s.withChart new).Sound := by
  rw [withChart_eq, h.plain]
  split
  · exact h
  · exact settled_kept ((over_plain new h.plain).symm ▸ over_clean hn h.clean h.plain)

theorem sound {s : Song} (h : InLibrary s) : s.Sound := by
  induction h with
  | made _ _ lines directives _ =>
    exact made_sound (plain_clean fun field value _ hv => read_clean directives field value hv)
  | after step _ ih =>
    cases step with
    | saved => exact made_sound ih.plainClean
    | reopened => exact made_sound ih.plainClean
    | edited change => exact edited_sound ih change
    | chart directives => exact withChart_sound ih (read_clean directives)
  | combined _ _ _ _ _ => exact made_sound (plain_clean fun field value _ hv => by cases field <;> simp [Chart.get] at hv)

theorem after_keeps {s : Song} (h : s.Sound) {step : Step} {credit : Credit} (same : step.changes credit = false) :
    covers ((s.after step).chart.names credit) (s.chart.names credit) = true := by
  cases step with
  | saved => have := settled_keeps ([s.sent.writers, s.sent.copyright].filter (fun line => line ≠ [] ∧ line ≠ notStated) ++ (s.sent.number.map numberLine).toList) s.chart false credit
             rwa [h.plain] at this
  | reopened => have := settled_keeps s.printed s.chart s.songbook credit; rwa [h.plain] at this
  | edited change =>
    exact covers_trans (settled_keeps _ _ _ credit) (fields_keep h change credit (by simpa [Step.changes] using same))
  | chart directives =>
    show covers ((s.withChart (Chart.read directives)).chart.names credit) _ = true
    rw [withChart_chart h]
    have : ((Chart.read directives).over s.chart).names credit = s.chart.names credit := by
      cases credit with
      | writers => simp only [Step.changes] at same; simp only [Chart.over, same]; rfl
      | copyright => simp only [Step.changes, Option.isSome_eq_false_iff, Option.isNone_iff_eq_none] at same
                     simp [Chart.over, Chart.names, same]
      | number => simp only [Step.changes, Option.isSome_eq_false_iff, Option.isNone_iff_eq_none] at same
                  simp [Chart.over, Chart.names, same]
    rw [this]; exact covers_refl _

theorem chart_says {s : Song} (h : s.Sound) {directives : List Text} {credit : Credit} (named : (Step.chart directives).changes credit = true) :
    (s.after (.chart directives)).chart.names credit = (Chart.read directives).plain.names credit := by
  show (s.withChart (Chart.read directives)).chart.names credit = _
  rw [withChart_chart h]
  cases credit with
  | writers => simp only [Step.changes] at named; simp only [Chart.over, named]; rfl
  | copyright => simp only [Step.changes, Option.isSome_iff_exists] at named
                 obtain ⟨v, named⟩ := named
                 simp [Chart.over, Chart.names, Chart.plain, named]
  | number => simp only [Step.changes, Option.isSome_iff_exists] at named
              obtain ⟨v, named⟩ := named
              simp [Chart.over, Chart.names, named]

theorem after_title (s : Song) (step : Step) (same : step.renames = false) : trim (s.after step).title = trim s.title := by
  cases step with
  | saved => exact trim_trim _
  | reopened => rfl
  | edited change =>
    have : change.title = none := by simpa [Step.renames] using same
    show trim (trim (change.title.getD s.title)) = _
    rw [this, trim_trim]; rfl
  | chart directives =>
    show trim (s.withChart (Chart.read directives)).title = _
    rw [withChart_eq]; split <;> rfl

/-! ## The rule -/

theorem R31 :
    -- 1. Every writer and copyright line of a chart is read, and what is written into a chart is read back the same.
    (∀ directives line field value separator, line ∈ directives → directive line = some (field, value) → value ≠ [] →
      field.separator = some separator → ∃ text, (Chart.read directives).get field = some text ∧ Entry separator text value) ∧
    (∀ s, InLibrary s → Chart.read s.chart.written = s.chart) ∧
    -- 2. A song prints every credit it is made from.
    (∀ title artist lines directives songbook,
      (∀ line ∈ lines, isCredit line → (Song.made title artist lines (Chart.read directives) songbook).prints (names line)) ∧
      ∀ credit, (Song.made title artist lines (Chart.read directives) songbook).prints ((Chart.read directives).plain.names credit)) ∧
    -- 3. Whatever a song prints is in its chart.
    (∀ s, InLibrary s → ∀ line ∈ s.printed, isCredit line → ∃ credit, covers (s.chart.names credit) (names line)) ∧
    -- 4. Over any run of steps the title and every credit no step changed are still there.
    (∀ s, InLibrary s → ∀ steps : List Step,
      ((∀ step ∈ steps, !step.renames) → trim (steps.foldl Song.after s).title = trim s.title) ∧
      ∀ credit, (∀ step ∈ steps, !step.changes credit) → (steps.foldl Song.after s).prints (s.chart.names credit)) ∧
    -- 5. A title or credit the person did change is what they gave, and the credit is printed.
    (∀ s change typed, change.title = some typed → (Song.edited s change).title = trim typed) ∧
    (∀ s, InLibrary s → ∀ change credit typed, change.of credit = some typed → typed ≠ s.field credit →
      (s.edited change).chart.names credit = saying typed credit ∧ (s.edited change).prints (saying typed credit)) ∧
    (∀ s, InLibrary s → ∀ directives credit, (Step.chart directives).changes credit →
      (s.after (.chart directives)).chart.names credit = (Chart.read directives).plain.names credit ∧
      (s.after (.chart directives)).prints ((Chart.read directives).plain.names credit)) ∧
    -- 6. A combined song prints every credit of both.
    (∀ name a b, InLibrary a → InLibrary b → ∀ line ∈ a.printed ++ b.printed, isCredit line → (Song.combined name a b).prints (names line)) := by
  refine ⟨fun _ _ _ _ _ hl hd ne hs => read_holds hl hd ne hs, fun s h => read_written (sound h).clean, ?_, fun s h => (sound h).named, ?_,
    fun _ _ _ h => by simp only [Song.edited, h]; rfl, ?_, ?_, ?_⟩
  · intro title artist lines directives songbook
    exact ⟨fun line hl credit => settled_lines lines _ songbook hl credit,
      fun credit => covers_trans (settled_prints lines _ songbook credit) (settled_keeps lines _ songbook credit)⟩
  · intro s h steps
    induction steps generalizing s with
    | nil => exact ⟨fun _ => rfl, fun credit _ => (sound h).prints credit⟩
    | cons step rest ih =>
      have next := ih (s.after step) (.after step h)
      refine ⟨fun same => ?_, fun credit same => ?_⟩
      · exact (next.1 fun st hs => same st (by simp [hs])).trans (after_title s step (by simpa using same step (by simp)))
      · exact covers_trans (next.2 credit fun st hs => same st (by simp [hs])) (after_keeps (sound h) (by simpa using same step (by simp)))
  · intro s h change credit typed ht ne
    have e := edited_says (sound h) ht ne
    exact ⟨e, e ▸ (edited_sound (sound h) change).prints credit⟩
  · intro s h directives credit named
    have e := chart_says (sound h) named
    exact ⟨e, e ▸ (sound (.after (.chart directives) h)).prints credit⟩
  · intro name a b _ _ line hl credit
    refine settled_lines _ _ _ ?_ credit
    by_cases ha : line ∈ a.printed
    · simp [ha]
    · have : line ∈ b.printed := by simpa [ha] using hl
      simp [ha, this]
