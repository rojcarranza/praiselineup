import Rules.R31.Design

/-! Lemmas for `Rules/R31.lean`: reading names from lines, what stays after tidying them, and the two places a song keeps its credits. -/

/-! ### Covering -/

theorem covers_iff {said asked : List Name} : covers said asked = true ↔ ∀ n ∈ asked, ∃ m ∈ said, m.says n = true := by
  simp [covers, List.all_eq_true, List.any_eq_true]

theorem Name.says_refl (n : Name) : n.says n = true := by simp [Name.says]

theorem Name.says_trans {a b c : Name} (h : a.says b = true) (k : b.says c = true) : a.says c = true := by
  simp only [Name.says, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at *
  grind

theorem covers_of_mem {said asked : List Name} (h : ∀ n ∈ asked, n ∈ said) : covers said asked = true :=
  covers_iff.2 fun n hn => ⟨n, h n hn, n.says_refl⟩

theorem covers_refl (said : List Name) : covers said said = true := covers_of_mem fun _ h => h

theorem covers_trans {a b c : List Name} (h : covers a b = true) (k : covers b c = true) : covers a c = true := by
  rw [covers_iff] at *
  intro n hn
  obtain ⟨m, hm, hmn⟩ := k n hn
  obtain ⟨l, hl, hlm⟩ := h m hm
  exact ⟨l, hl, Name.says_trans hlm hmn⟩

theorem covers_more {a b c : List Name} (h : ∀ n ∈ b, n ∈ a) (k : covers b c = true) : covers a c = true :=
  covers_trans (covers_of_mem h) k

theorem covers_nil (said : List Name) : covers said [] = true := by simp [covers]

theorem covers_lines {said : List Name} {lines : List Text} :
    covers said (namesOf lines) = true ↔ ∀ line ∈ lines, covers said (names line) = true := by
  simp only [covers_iff, namesOf, List.mem_flatMap]
  exact ⟨fun h line hl n hn => h n ⟨line, hl, hn⟩, fun h n ⟨line, hl, hn⟩ => h line hl n hn⟩

theorem covers_line {line : Text} {lines : List Text} (h : line ∈ lines) : covers (namesOf lines) (names line) = true :=
  covers_lines.1 (covers_refl _) line h

theorem namesOf_append (a b : List Text) : namesOf (a ++ b) = namesOf a ++ namesOf b := by simp [namesOf]

theorem add_covers (kept : List Text) (line : Text) :
    covers (namesOf (add kept line)) (namesOf kept) = true ∧ covers (namesOf (add kept line)) (names line) = true := by
  unfold add
  split
  · next h => exact ⟨covers_refl _, h⟩
  · have hl : covers (namesOf ((kept.filter fun k => !covers (names line) (names k)) ++ [line])) (names line) = true := covers_line (by simp)
    refine ⟨covers_lines.2 fun k hk => ?_, hl⟩
    by_cases h : covers (names line) (names k) = true
    · exact covers_trans hl h
    · exact covers_line (by simp [hk, h])

theorem tidied_from (lines kept : List Text) : covers (namesOf (lines.foldl add kept)) (namesOf (kept ++ lines)) = true := by
  induction lines generalizing kept with
  | nil => simp [covers_refl]
  | cons line rest ih =>
    refine covers_trans (ih (add kept line)) ?_
    have h := add_covers kept line
    rw [covers_lines]
    intro l hl
    simp only [List.mem_append, List.mem_cons] at hl
    rw [namesOf_append]
    rcases hl with hl | rfl | hl
    · exact covers_more (by simp +contextual) (covers_lines.1 h.1 l hl)
    · exact covers_more (by simp +contextual) h.2
    · exact covers_more (by simp +contextual) (covers_line hl)

theorem tidied_covers (lines : List Text) : covers (namesOf (tidied lines)) (namesOf lines) = true := by
  have h := tidied_from lines []
  rwa [List.nil_append] at h

theorem mem_add {kept : List Text} {line l : Text} (h : l ∈ add kept line) : l ∈ kept ∨ l = line := by
  unfold add at h
  split at h
  · exact .inl h
  · simp at h; grind

theorem mem_tidied {lines : List Text} {l : Text} (h : l ∈ tidied lines) : l ∈ lines := by
  suffices ∀ (lines kept : List Text), l ∈ lines.foldl add kept → l ∈ kept ∨ l ∈ lines by simpa using this lines [] h
  intro lines
  induction lines with
  | nil => intro kept h; exact .inl h
  | cons line rest ih =>
    intro kept h
    rcases ih _ h with h | h
    · rcases mem_add h with h | rfl <;> simp [*]
    · simp [h]

theorem names_tidied_one (line : Text) : namesOf (tidied [line]) = names line := by
  simp only [tidied, List.foldl, add]
  split
  · next h =>
    have : names line = [] := by
      cases hn : names line with
      | nil => rfl
      | cons n _ => rw [covers_iff] at h; simpa [namesOf] using h n (by simp [hn])
    simp [namesOf, this]
  · simp [namesOf]

/-! ### Trimming -/

theorem isSpace_isBreak {c : Char} (h : isSpace c = true) : isBreak c = false := by
  simp only [isSpace, Bool.or_eq_true, beq_iff_eq] at h
  rcases h with rfl | rfl <;> decide

theorem trim_cons {c : Char} (h : isSpace c = true) (t : Text) : trim (c :: t) = trim t := by simp [trim, h]

theorem trim_concat {c : Char} (h : isSpace c = true) (t : Text) : trim (t ++ [c]) = trim t := by
  unfold trim
  rw [List.dropWhile_append]
  split
  · next e => simp only [List.isEmpty_iff] at e; simp [e, h]
  · simp [h]

/-- A text with no space at either end. -/
def Tidy (t : Text) : Prop := (∀ c, t.head? = some c → isSpace c = false) ∧ ∀ c, t.getLast? = some c → isSpace c = false

theorem dropWhile_head {t : Text} {c : Char} (h : (t.dropWhile isSpace).head? = some c) : isSpace c = false := by
  have := List.head?_dropWhile_not isSpace t
  rw [h] at this; exact this

theorem trim_of_tidy {t : Text} (h : Tidy t) : trim t = t := by
  have drop : ∀ {u : Text}, (∀ c, u.head? = some c → isSpace c = false) → u.dropWhile isSpace = u := by
    intro u hu
    cases u with
    | nil => rfl
    | cons c _ => simp [hu c rfl]
  unfold trim
  rw [drop h.1, drop (by simpa using h.2), List.reverse_reverse]

theorem trim_rest (t : Text) : trim t ++ ((t.dropWhile isSpace).reverse.takeWhile isSpace).reverse = t.dropWhile isSpace := by
  unfold trim
  rw [← List.reverse_append, List.takeWhile_append_dropWhile, List.reverse_reverse]

theorem trim_tidy (t : Text) : Tidy (trim t) := by
  constructor
  · intro c hc
    refine dropWhile_head (t := t) ?_
    rw [← trim_rest]
    cases ht : trim t with
    | nil => simp [ht] at hc
    | cons d _ => simp [ht] at hc ⊢; exact hc
  · intro c hc
    simp only [trim, List.getLast?_reverse] at hc
    exact dropWhile_head hc

theorem trim_trim (t : Text) : trim (trim t) = trim t := trim_of_tidy (trim_tidy t)

theorem tidy_iff {t : Text} : trim t = t ↔ Tidy t := ⟨fun h => h ▸ trim_tidy t, trim_of_tidy⟩

theorem trim_ends (t : Text) : ∃ a b, t = a ++ trim t ++ b ∧ (∀ c ∈ a, isSpace c = true) ∧ ∀ c ∈ b, isSpace c = true := by
  refine ⟨t.takeWhile isSpace, ((t.dropWhile isSpace).reverse.takeWhile isSpace).reverse, ?_, ?_, ?_⟩
  · rw [List.append_assoc, trim_rest, List.takeWhile_append_dropWhile]
  · intro c hc; exact List.all_eq_true.1 List.all_takeWhile c hc
  · intro c hc; exact List.all_eq_true.1 List.all_takeWhile c (List.mem_reverse.1 hc)

/-! ### The names of a line -/

theorem pieces_ne (t : Text) : pieces t ≠ [] := by
  cases t with
  | nil => simp [pieces]
  | cons c rest => unfold pieces; split; · simp
                   · split <;> simp

theorem pieces_break {x : Char} (hx : isBreak x = true) (a b : Text) : pieces (a ++ x :: b) = pieces a ++ pieces b := by
  induction a with
  | nil => simp [pieces, hx]
  | cons c a ih =>
    simp only [List.cons_append, pieces, ih]
    split
    · rfl
    · cases h : pieces a with
      | nil => exact absurd h (pieces_ne a)
      | cons p o => rfl

theorem pieces_whole {t : Text} (h : ∀ c ∈ t, isBreak c = false) : pieces t = [t] := by
  induction t with
  | nil => rfl
  | cons c t ih => simp [pieces, h c (by simp), ih fun d hd => h d (by simp [hd])]

theorem pieces_concat {x : Char} (hx : isBreak x = false) (a : Text) :
    ∃ init last, pieces a = init ++ [last] ∧ pieces (a ++ [x]) = init ++ [last ++ [x]] := by
  induction a with
  | nil => exact ⟨[], [], rfl, by simp [pieces, hx]⟩
  | cons c a ih =>
    obtain ⟨init, last, h, k⟩ := ih
    by_cases hc : isBreak c = true
    · exact ⟨[] :: init, last, by simp [pieces, hc, h], by simp [pieces, hc, k]⟩
    · cases init with
      | nil => exact ⟨[], c :: last, by simp [pieces, hc, h], by simp [pieces, hc, k]⟩
      | cons i is => exact ⟨(c :: i) :: is, last, by simp [pieces, hc, h], by simp [pieces, hc, k]⟩

theorem names_cons {c : Char} (h : isSpace c = true) (t : Text) : names (c :: t) = names t := by
  have : (pieces (c :: t)).map trim = (pieces t).map trim := by
    simp only [pieces, isSpace_isBreak h]
    cases ht : pieces t with
    | nil => exact absurd ht (pieces_ne t)
    | cons p o => simp [trim_cons h]
  simp [names, this]

theorem names_concat {c : Char} (h : isSpace c = true) (t : Text) : names (t ++ [c]) = names t := by
  obtain ⟨init, last, a, b⟩ := pieces_concat (isSpace_isBreak h) t
  simp [names, a, b, trim_concat h]

theorem names_before {a : Text} (h : ∀ c ∈ a, isSpace c = true) (t : Text) : names (a ++ t) = names t := by
  induction a with
  | nil => rfl
  | cons c a ih => rw [List.cons_append, names_cons (h c (by simp)), ih fun d hd => h d (by simp [hd])]

theorem names_after {b : Text} (h : ∀ c ∈ b, isSpace c = true) (t : Text) : names (t ++ b) = names t := by
  induction b generalizing t with
  | nil => simp
  | cons c b ih =>
    rw [show t ++ c :: b = (t ++ [c]) ++ b by simp, ih (fun d hd => h d (by simp [hd])), names_concat (h c (by simp))]

theorem names_trim (t : Text) : names (trim t) = names t := by
  obtain ⟨a, b, h, ha, hb⟩ := trim_ends t
  conv => rhs; rw [h, names_after hb, names_before ha]

theorem names_nil : names [] = [] := by decide

theorem names_beside {x : Char} (hx : isBreak x = true) (a b : Text) : names (a ++ [' ', x, ' '] ++ b) = names a ++ names b := by
  have h : a ++ [' ', x, ' '] ++ b = (a ++ [' ']) ++ x :: (' ' :: b) := by simp
  have k : names (a ++ [' ']) = names a := names_concat (by decide) a
  have l : names (' ' :: b) = names b := names_cons (by decide) b
  rw [← k, ← l, h]
  simp only [names, pieces_break hx, List.map_append, List.filter_append]

theorem names_joined {x : Char} (hx : isBreak x = true) (lines : List Text) : names (joined [' ', x, ' '] lines) = namesOf lines := by
  induction lines with
  | nil => exact names_nil
  | cons line rest ih =>
    cases rest with
    | nil => simp [joined, namesOf]
    | cons next rest => rw [joined, names_beside hx, ih]; simp [namesOf]; simp

/-! ### The number -/

theorem mem_digits {t : Text} {c : Char} (h : c ∈ digits t) : c.isDigit = true := by simp [digits] at h; exact h.2

theorem digits_of {t : Text} (h : ∀ c ∈ t, c.isDigit = true) : digits t = t := by simpa [digits] using h

theorem digits_digits (t : Text) : digits (digits t) = digits t := digits_of fun _ => mem_digits

theorem digit_not_space {c : Char} (h : c.isDigit = true) : isSpace c = false := by
  simp only [isSpace, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
  constructor <;> (rintro rfl; exact absurd h (by decide))

theorem mem_firstNumber {t : Text} {c : Char} (h : c ∈ firstNumber t) : c.isDigit = true := mem_digits h

theorem firstNumber_of {t : Text} (h : ∀ c ∈ t, c.isDigit = true) : firstNumber t = t := by
  have start : t.dropWhile (!·.isDigit) = t := by
    cases t with
    | nil => rfl
    | cons c _ => simp [h c (by simp)]
  have whole : t.takeWhile inNumber = t := by
    simpa using List.takeWhile_append_of_pos (p := inNumber) (l₁ := t) (l₂ := []) fun c hc => by simp [inNumber, h c hc]
  rw [firstNumber, start, whole]
  exact digits_of h

/-- The spaces around a number say nothing of it. -/
theorem firstNumber_trim (t : Text) : firstNumber (trim t) = firstNumber t := by
  obtain ⟨a, b, h, ha, hb⟩ := trim_ends t
  have no {c : Char} (h : isSpace c = true) : c.isDigit = false := by
    cases d : c.isDigit with
    | false => rfl
    | true => simp [digit_not_space d] at h
  have none {u : Text} (hu : ∀ c ∈ u, isSpace c = true) : digits (u.takeWhile inNumber) = [] :=
    List.filter_eq_nil_iff.2 fun c hc => by simp [no (hu c ((List.takeWhile_sublist _).mem hc))]
  have before : t.dropWhile (!·.isDigit) = (trim t ++ b).dropWhile (!·.isDigit) := by
    conv => lhs; rw [h, List.append_assoc]
    rw [List.dropWhile_append_of_pos fun c hc => by simp [no (ha c hc)]]
  rw [firstNumber, firstNumber, before, List.dropWhile_append]
  split
  · next e =>
    have gone : b.dropWhile (!·.isDigit) = [] := by
      simpa using List.dropWhile_append_of_pos (p := (!·.isDigit)) (l₁ := b) (l₂ := []) fun c hc => by simp [no (hb c hc)]
    rw [List.isEmpty_iff.1 e, gone]
  · rw [List.takeWhile_append]
    split
    · next e =>
      rw [digits, digits, List.filter_append, (List.takeWhile_sublist _).eq_of_length e]
      simp [show (b.takeWhile inNumber).filter Char.isDigit = [] from none hb]
    · rfl

theorem digit_not_break {c : Char} (h : c.isDigit = true) : isBreak c = false := by
  simp only [isBreak, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
  refine ⟨⟨?_, ?_⟩, ?_⟩ <;> (rintro rfl; exact absurd h (by decide))

theorem numberIn_some {line d : Text} (h : numberIn line = some d) :
    ∃ rest, line = numberTag ++ rest ∧ (∀ c ∈ rest, isBreak c = false) ∧ d = digits rest ∧ d ≠ [] := by
  simp only [numberIn] at h
  split at h
  · next k =>
    simp only [Bool.and_eq_true, List.all_eq_true, bne_iff_ne] at k
    obtain ⟨⟨p, all⟩, ne⟩ := k
    obtain ⟨rest, rfl⟩ := List.isPrefixOf_iff_prefix.1 p
    rw [List.drop_left] at all h ne
    refine ⟨rest, rfl, fun c hc => ?_, by simpa using h.symm, by simp at h; exact h ▸ ne⟩
    have := all c hc
    simp only [inNumber, Bool.or_eq_true, beq_iff_eq] at this
    rcases this with (hd | rfl) | rfl
    · exact digit_not_break hd
    · decide
    · decide
  · exact absurd h (by simp)

theorem numberIn_line {d : Text} (h : ∀ c ∈ d, c.isDigit = true) (ne : d ≠ []) : numberIn (numberLine d) = some d := by
  have p : numberTag.isPrefixOf (numberTag ++ d) = true := List.isPrefixOf_iff_prefix.2 ⟨d, rfl⟩
  have all : d.all inNumber = true := List.all_eq_true.2 fun c hc => by simp [inNumber, h c hc]
  simp [numberIn, numberLine, digits_of h, p, all, ne]

theorem numberTag_ends : ∀ c ∈ numberTag, isBreak c = false := by decide

/-- A line that is a number and nothing more names that number, however its digits are parted. -/
theorem names_number {line d : Text} (tidy : trim line = line) (h : numberIn line = some d) : names line = [⟨none, numberLine d⟩] := by
  obtain ⟨rest, e, brk, _, _⟩ := numberIn_some h
  have whole : pieces line = [line] := pieces_whole fun c hc => by
    rw [e] at hc
    rcases List.mem_append.1 hc with hc | hc
    · exact numberTag_ends c hc
    · exact brk c hc
  have ne : line ≠ [] := by rw [e]; simp [numberTag]
  simp [names, whole, tidy, ne, Name.read, h]

theorem numberLine_tidy {d : Text} (h : ∀ c ∈ d, c.isDigit = true) (ne : d ≠ []) : trim (numberLine d) = numberLine d := by
  refine trim_of_tidy ⟨fun c hc => ?_, fun c hc => ?_⟩
  · have : c = 'C' := by simpa [numberLine, numberTag] using hc.symm
    subst this; decide
  · rw [numberLine, List.getLast?_append, List.getLast?_eq_some_getLast ne, Option.some_or] at hc
    exact digit_not_space (h c (Option.some.inj hc ▸ List.getLast_mem ne))

theorem names_numberLine {line d : Text} (tidy : trim line = line) (h : numberIn line = some d) : names line = names (numberLine d) := by
  obtain ⟨_, _, _, hd, ne⟩ := numberIn_some h
  have all : ∀ c ∈ d, c.isDigit = true := fun c hc => mem_digits (hd ▸ hc)
  rw [names_number tidy h, names_number (numberLine_tidy all ne) (numberIn_line all ne)]

/-! ### The two places agree -/

theorem settle_eq (printed chart : List Text) : settle printed chart =
    if covers (namesOf chart) (namesOf (tidied printed)) then
      (if covers (namesOf (tidied printed)) (namesOf chart) then tidied printed else chart, true)
    else (tidied (tidied printed ++ chart), false) := rfl

theorem settle_covers (printed chart : List Text) :
    covers (namesOf (settle printed chart).1) (namesOf printed) = true ∧ covers (namesOf (settle printed chart).1) (namesOf chart) = true := by
  rw [settle_eq]
  have t := tidied_covers printed
  split
  · next h =>
    split
    · next k => exact ⟨t, k⟩
    · exact ⟨covers_trans h t, covers_refl _⟩
  · have u := tidied_covers (tidied printed ++ chart)
    exact ⟨covers_trans (covers_trans u (covers_more (by simp +contextual [namesOf_append]) (covers_refl _))) t,
      covers_trans u (covers_more (by simp +contextual [namesOf_append]) (covers_refl _))⟩

theorem settle_said {printed chart : List Text} (h : (settle printed chart).2 = true) :
    covers (namesOf chart) (namesOf (settle printed chart).1) = true := by
  rw [settle_eq] at *
  split at h
  · next k => simp only [k, ite_true]; split
              · exact k
              · exact covers_refl _
  · simp at h

theorem settle_ne {printed chart : List Text} (h : (settle printed chart).2 = false) : (settle printed chart).1 ≠ [] := by
  intro e
  have c := settle_covers printed chart
  rw [e] at c
  rw [settle_eq] at h
  split at h
  · simp at h
  · next k =>
    apply k
    have none : ∀ {lines : List Text}, covers (namesOf []) (namesOf lines) = true → namesOf lines = [] := by
      intro lines hl
      cases hn : namesOf lines with
      | nil => rfl
      | cons n _ => rw [hn, covers_iff] at hl; simpa [namesOf] using hl n (by simp)
    have p := none (covers_trans c.1 (covers_lines.2 fun l hl => covers_line (mem_tidied hl)))
    rw [p]; exact covers_nil _

theorem mem_settle {printed chart : List Text} {l : Text} (h : l ∈ (settle printed chart).1) : l ∈ printed ∨ l ∈ chart := by
  rw [settle_eq] at h
  split at h
  · simp only at h
    split at h
    · exact .inl (mem_tidied h)
    · exact .inr h
  · have := mem_tidied h
    simp only [List.mem_append] at this
    exact this.imp_left mem_tidied

theorem settle_nothing (chart : List Text) : (settle [] chart).2 = true := by simp [settle, tidied, namesOf, covers_nil]

theorem namesOf_one (line : Text) : namesOf [line] = names line := by simp [namesOf]

theorem dot : joined " · ".toList = joined [' ', '·', ' '] := rfl
theorem bar : joined " | ".toList = joined [' ', '|', ' '] := rfl

/-- What `Credits.settled` works out on the way. -/
abbrev writersOf (lines : List Text) (chart : Chart) (songbook : Bool) : List Text × Bool :=
  settle (linesOf .writer (sorted chart.plain songbook lines)) chart.plain.writerLines
abbrev numberOf (lines : List Text) (chart : Chart) (songbook : Bool) : Option Text :=
  chart.plain.number <|> (numbersOf (sorted chart.plain songbook lines)).head?
abbrev rightsOf (lines : List Text) (chart : Chart) (songbook : Bool) : List Text × Bool :=
  settle (linesOf .rights (sorted chart.plain songbook lines)
    ++ ((numbersOf (sorted chart.plain songbook lines)).filter (some · ≠ numberOf lines chart songbook)).map numberLine) chart.plain.copyright.toList

section
variable (lines : List Text) (chart : Chart) (songbook : Bool)

theorem settled_chart : (Credits.settled lines chart songbook).chart = {
    artist := if (writersOf lines chart songbook).2 then chart.plain.artist else some (joined " · ".toList (writersOf lines chart songbook).1)
    composer := if (writersOf lines chart songbook).2 then chart.plain.composer else none
    lyricist := if (writersOf lines chart songbook).2 then chart.plain.lyricist else none
    copyright := if (rightsOf lines chart songbook).2 then chart.plain.copyright else some (joined " | ".toList (rightsOf lines chart songbook).1)
    number := numberOf lines chart songbook } := rfl

theorem settled_writers : covers ((Credits.settled lines chart songbook).chart.names .writers) (namesOf (writersOf lines chart songbook).1) = true
    ∧ covers (namesOf (writersOf lines chart songbook).1) ((Credits.settled lines chart songbook).chart.names .writers) = true
    ∧ covers ((Credits.settled lines chart songbook).chart.names .writers) (chart.names .writers) = true := by
  have c := settle_covers (linesOf .writer (sorted chart.plain songbook lines)) chart.plain.writerLines
  cases h : (writersOf lines chart songbook).2 with
  | true =>
    have e : (Credits.settled lines chart songbook).chart.names .writers = namesOf chart.plain.writerLines := by
      rw [settled_chart, h]; rfl
    rw [e]
    exact ⟨settle_said h, c.2, covers_refl _⟩
  | false =>
    have e : (Credits.settled lines chart songbook).chart.names .writers = namesOf (writersOf lines chart songbook).1 := by
      rw [settled_chart, h, dot]
      show namesOf (tidied [joined [' ', '·', ' '] (writersOf lines chart songbook).1]) = _
      rw [names_tidied_one, names_joined (by decide)]
    rw [e]
    exact ⟨covers_refl _, covers_refl _, c.2⟩

theorem settled_copyright : covers ((Credits.settled lines chart songbook).chart.names .copyright) (namesOf (rightsOf lines chart songbook).1) = true
    ∧ covers (namesOf (rightsOf lines chart songbook).1) ((Credits.settled lines chart songbook).chart.names .copyright) = true
    ∧ covers ((Credits.settled lines chart songbook).chart.names .copyright) (chart.names .copyright) = true := by
  have c := settle_covers (linesOf .rights (sorted chart.plain songbook lines)
    ++ ((numbersOf (sorted chart.plain songbook lines)).filter (some · ≠ numberOf lines chart songbook)).map numberLine) chart.plain.copyright.toList
  cases h : (rightsOf lines chart songbook).2 with
  | true =>
    have e : (Credits.settled lines chart songbook).chart.names .copyright = namesOf chart.plain.copyright.toList := by
      rw [settled_chart, h]; rfl
    rw [e]
    exact ⟨settle_said h, c.2, covers_refl _⟩
  | false =>
    have e : (Credits.settled lines chart songbook).chart.names .copyright = namesOf (rightsOf lines chart songbook).1 := by
      rw [settled_chart, h, bar]
      show namesOf [joined [' ', '|', ' '] (rightsOf lines chart songbook).1] = _
      rw [namesOf_one, names_joined (by decide)]
    rw [e]
    exact ⟨covers_refl _, covers_refl _, c.2⟩

theorem settled_number : (Credits.settled lines chart songbook).chart.number = numberOf lines chart songbook := rfl

theorem settled_keeps (credit : Credit) :
    covers ((Credits.settled lines chart songbook).chart.names credit) (chart.plain.names credit) = true := by
  cases credit with
  | writers => exact (settled_writers lines chart songbook).2.2
  | copyright => exact (settled_copyright lines chart songbook).2.2
  | number =>
    simp only [Chart.names, settled_number, numberOf]
    cases h : chart.plain.number with
    | none => simp [namesOf, covers_nil]
    | some n => simp [covers_refl]

theorem printed_eq : (Credits.settled lines chart songbook).printed =
    linesOf .combined (sorted chart.plain songbook lines) ++ (writersOf lines chart songbook).1 ++ (rightsOf lines chart songbook).1.filter (numberIn · = none)
      ++ (if (rightsOf lines chart songbook).1 = [] then (linesOf .notStated (sorted chart.plain songbook lines)).take 1 else [])
      ++ ((numberOf lines chart songbook).map numberLine).toList
      ++ (rightsOf lines chart songbook).1.filter (numberIn · ≠ none) ++ linesOf .church (sorted chart.plain songbook lines) := rfl

theorem writers_printed {l : Text} (h : l ∈ (writersOf lines chart songbook).1) : l ∈ (Credits.settled lines chart songbook).printed := by
  rw [printed_eq]; simp only [List.mem_append]; simp [h]

theorem rights_printed {l : Text} (h : l ∈ (rightsOf lines chart songbook).1) : l ∈ (Credits.settled lines chart songbook).printed := by
  rw [printed_eq]; simp only [List.mem_append, List.mem_filter]
  by_cases n : numberIn l = none <;> simp [h, n]

theorem number_printed {n : Text} (h : numberOf lines chart songbook = some n) :
    numberLine n ∈ (Credits.settled lines chart songbook).printed := by
  rw [printed_eq]; simp only [List.mem_append]; simp [h]

theorem settled_prints (credit : Credit) :
    covers (namesOf (Credits.settled lines chart songbook).printed) ((Credits.settled lines chart songbook).chart.names credit) = true := by
  cases credit with
  | writers =>
    exact covers_trans (covers_lines.2 fun l h => covers_line (writers_printed lines chart songbook h)) (settled_writers lines chart songbook).2.1
  | copyright =>
    exact covers_trans (covers_lines.2 fun l h => covers_line (rights_printed lines chart songbook h)) (settled_copyright lines chart songbook).2.1
  | number =>
    simp only [Chart.names, settled_number]
    refine covers_lines.2 fun l h => ?_
    simp only [Option.mem_toList, Option.map_eq_some_iff] at h
    obtain ⟨n, h, rfl⟩ := h
    exact covers_line (number_printed lines chart songbook h)

/-! ### Every line is somewhere -/

theorem mem_sorted {l : Text} (h : l ∈ lines) (said : Chart) : ∃ i, (trim l, kindOf said songbook (trim l) i) ∈ sorted said songbook lines := by
  obtain ⟨i, hi, e⟩ := List.mem_iff_getElem.1 h
  refine ⟨i, List.mem_map.2 ⟨(trim l, i), ?_, rfl⟩⟩
  rw [List.mk_mem_zipIdx_iff_getElem?]
  simp [hi, e]

theorem of_mem_sorted {said : Chart} {l : Text} {kind : Kind} (h : (l, kind) ∈ sorted said songbook lines) :
    trim l = l ∧ ∃ i, kindOf said songbook l i = kind := by
  obtain ⟨⟨l', i⟩, hi, e⟩ := List.mem_map.1 h
  simp only [Prod.mk.injEq] at e
  obtain ⟨rfl, rfl⟩ := e
  have := List.mem_zipIdx hi
  obtain ⟨_, _, e⟩ := this
  simp only [List.getElem_map] at e
  exact ⟨by rw [e, trim_trim], i, rfl⟩

theorem mem_linesOf {kind : Kind} {l : Text} {all : List (Text × Kind)} : l ∈ linesOf kind all ↔ (l, kind) ∈ all := by
  simp [linesOf]

theorem mem_numbersOf {d : Text} {all : List (Text × Kind)} : d ∈ numbersOf all ↔ ∃ l, (l, .number d) ∈ all := by
  simp only [numbersOf, List.mem_filterMap]
  constructor
  · rintro ⟨⟨l, k⟩, h, e⟩
    cases k <;> simp at e
    subst e; exact ⟨l, h⟩
  · rintro ⟨l, h⟩; exact ⟨_, h, rfl⟩

end

theorem kind_number {said : Chart} {songbook : Bool} {l d : Text} {i : Nat} (h : kindOf said songbook l i = .number d) : numberIn l = some d := by
  unfold kindOf at h
  (repeat' split at h) <;> simp_all

theorem kind_notStated {said : Chart} {songbook : Bool} {l : Text} {i : Nat} (h : kindOf said songbook l i = .notStated) : l = notStated := by
  unfold kindOf at h
  (repeat' split at h) <;> simp_all

theorem kind_church {said : Chart} {songbook : Bool} {l : Text} {i : Nat} (h : kindOf said songbook l i = .church) :
    churchTag.isPrefixOf l = true := by
  unfold kindOf at h
  (repeat' split at h) <;> simp_all

theorem kind_combined {said : Chart} {songbook : Bool} {l : Text} {i : Nat} (h : kindOf said songbook l i = .combined) :
    combinedTag.isPrefixOf l = true := by
  unfold kindOf at h
  (repeat' split at h) <;> simp_all

theorem kind_nothing {said : Chart} {songbook : Bool} {l : Text} {i : Nat} (h : kindOf said songbook l i = .nothing) : saysNothing l = true := by
  unfold kindOf at h
  (repeat' split at h) <;> simp_all

/-- Every credit line a song is made from is printed. -/
theorem settled_lines (lines : List Text) (chart : Chart) (songbook : Bool) {l : Text} (hl : l ∈ lines) (credit : isCredit l = true) :
    covers (namesOf (Credits.settled lines chart songbook).printed) (names l) = true := by
  rw [← names_trim]
  obtain ⟨i, hi⟩ := mem_sorted lines songbook hl chart.plain
  simp only [isCredit, Bool.not_eq_true', Bool.or_eq_false_iff, beq_eq_false_iff_ne] at credit
  obtain ⟨⟨⟨c1, c2⟩, c4⟩, c3⟩ := credit
  cases hk : kindOf chart.plain songbook (trim l) i with
  | nothing => rw [kind_nothing hk] at c3; simp at c3
  | church => rw [kind_church hk] at c1; simp at c1
  | notStated => exact absurd (kind_notStated hk) c2
  | combined => rw [kind_combined hk] at c4; simp at c4
  | writer =>
    rw [hk] at hi
    exact covers_trans (covers_lines.2 fun l h => covers_line (writers_printed lines chart songbook h))
      (covers_lines.1 (settle_covers _ _).1 _ (mem_linesOf.2 hi))
  | rights =>
    rw [hk] at hi
    exact covers_trans (covers_lines.2 fun l h => covers_line (rights_printed lines chart songbook h))
      (covers_lines.1 (settle_covers _ _).1 _ (List.mem_append_left _ (mem_linesOf.2 hi)))
  | number d =>
    rw [hk] at hi
    rw [names_numberLine (trim_trim l) (kind_number hk)]
    by_cases h : some d = numberOf lines chart songbook
    · exact covers_line (number_printed lines chart songbook h.symm)
    · refine covers_trans (covers_lines.2 fun l h => covers_line (rights_printed lines chart songbook h))
        (covers_lines.1 (settle_covers _ _).1 _ (List.mem_append_right _ (List.mem_map.2 ⟨d, ?_, rfl⟩)))
      exact List.mem_filter.2 ⟨mem_numbersOf.2 ⟨_, hi⟩, by simpa using h⟩

/-- Every credit line a song prints is in its chart. -/
theorem settled_named (lines : List Text) (chart : Chart) (songbook : Bool) {l : Text}
    (hl : l ∈ (Credits.settled lines chart songbook).printed) (credit : isCredit l = true) :
    ∃ part, covers ((Credits.settled lines chart songbook).chart.names part) (names l) = true := by
  rw [printed_eq] at hl
  simp only [List.mem_append, List.mem_filter] at hl
  have rights (h : l ∈ (rightsOf lines chart songbook).1) := covers_trans (settled_copyright lines chart songbook).1 (covers_line h)
  rcases hl with (((((h | h) | h) | h) | h) | h) | h
  · obtain ⟨t, i, k⟩ := of_mem_sorted lines songbook (mem_linesOf.1 h)
    simp [isCredit, t, kind_combined k] at credit
  · exact ⟨.writers, covers_trans (settled_writers lines chart songbook).1 (covers_line h)⟩
  · exact ⟨.copyright, rights h.1⟩
  · split at h
    · have := List.mem_of_mem_take h
      obtain ⟨_, i, k⟩ := of_mem_sorted lines songbook (mem_linesOf.1 this)
      rw [kind_notStated k] at credit
      exact absurd credit (by decide)
    · simp at h
  · exact ⟨.number, covers_line h⟩
  · exact ⟨.copyright, rights h.1⟩
  · obtain ⟨t, i, k⟩ := of_mem_sorted lines songbook (mem_linesOf.1 h)
    simp [isCredit, t, kind_church k] at credit

/-! ### What a chart's lines say -/

/-- Every value a chart holds is a text with something in it and no space at either end. -/
def Chart.Clean (c : Chart) : Prop := ∀ field value, c.get field = some value → trim value = value ∧ value ≠ []

theorem get_set (c : Chart) (value : Text) (field other : Field) :
    (c.set value field).get other = if other = field then some value else c.get other := by
  cases field <;> cases other <;> rfl

theorem tidy_join {a sep b : Text} (ha : trim a = a) (hb : trim b = b) (na : a ≠ []) (nb : b ≠ []) :
    trim (a ++ sep ++ b) = a ++ sep ++ b ∧ a ++ sep ++ b ≠ [] := by
  refine ⟨trim_of_tidy ⟨fun c hc => ?_, fun c hc => ?_⟩, by simp [na]⟩
  · refine (tidy_iff.1 ha).1 c ?_
    cases a with
    | nil => exact absurd rfl na
    | cons d _ => simpa using hc
  · refine (tidy_iff.1 hb).2 c ?_
    rwa [List.getLast?_append, List.getLast?_eq_some_getLast nb, Option.some_or, ← List.getLast?_eq_some_getLast nb] at hc

theorem take_clean {c : Chart} (h : c.Clean) (field : Field) {value : Text} (tidy : trim value = value) : (c.take field value).Clean := by
  unfold Chart.take
  split
  · exact h
  · next ne =>
    split
    · next separator held hs hh =>
      split
      · exact h
      · intro other v hv
        rw [get_set] at hv
        split at hv
        · obtain rfl := Option.some.inj hv
          have := h _ _ hh
          exact tidy_join this.1 tidy this.2 ne
        · exact h _ _ hv
    · intro other v hv
      rw [get_set] at hv
      split at hv
      · obtain rfl := Option.some.inj hv; exact ⟨tidy, ne⟩
      · exact h _ _ hv

theorem directive_tidy {line value : Text} {field : Field} (h : directive line = some (field, value)) : trim value = value := by
  simp only [directive] at h
  split at h
  · split at h
    · simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
      obtain ⟨_, _, _, rfl⟩ := h; exact trim_trim _
    · simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
      obtain ⟨_, _, _, rfl⟩ := h; exact trim_trim _
  · simp at h

theorem read_clean (lines : List Text) : (Chart.read lines).Clean := by
  unfold Chart.read
  suffices ∀ c : Chart, c.Clean → (lines.foldl Chart.with c).Clean by
    refine this {} ?_
    intro field value h; cases field <;> simp [Chart.get] at h
  induction lines with
  | nil => exact fun _ h => h
  | cons line rest ih =>
    intro c h
    refine ih _ ?_
    unfold Chart.with
    split
    · next e => exact take_clean h _ (directive_tidy e)
    · exact h

/-- `value` stands in the chart's `field`. -/
def Chart.Holds (c : Chart) (field : Field) (separator value : Text) : Prop := ∃ text, c.get field = some text ∧ Entry separator text value

theorem take_holds {c : Chart} {field : Field} {separator value : Text} (hs : field.separator = some separator) (ne : value ≠ []) :
    (c.take field value).Holds field separator value := by
  unfold Chart.take
  rw [ite_eq_right ne, hs]
  split
  · next sep held e hh =>
    obtain rfl := Option.some.inj e
    split
    · next h => exact ⟨held, hh, h⟩
    · refine ⟨held ++ separator ++ value, by simp [get_set], ?_⟩
      exact ⟨separator ++ held, [], by simp⟩
  · exact ⟨value, by simp [get_set], List.infix_rfl⟩

theorem take_keeps {c : Chart} {field other : Field} {separator value old : Text} (hs : field.separator = some separator)
    (h : c.Holds field separator old) : (c.take other value).Holds field separator old := by
  obtain ⟨text, ht, entry⟩ := h
  unfold Chart.take
  split
  · exact ⟨text, ht, entry⟩
  · by_cases same : other = field
    · subst same
      rw [hs, ht]
      simp only
      split
      · exact ⟨text, ht, entry⟩
      · refine ⟨text ++ separator ++ value, by simp [get_set], ?_⟩
        obtain ⟨a, b, e⟩ := entry
        refine ⟨a, b ++ value ++ separator, ?_⟩
        have := congrArg (· ++ value ++ separator) e
        simpa [List.append_assoc] using this
    · have : ∀ v, ((c.set v other).get field) = some text := fun v => by rw [get_set, ite_eq_right (Ne.symm same), ht]
      split
      · split
        · exact ⟨text, ht, entry⟩
        · exact ⟨text, this _, entry⟩
      · exact ⟨text, this _, entry⟩

theorem read_holds {lines : List Text} {line : Text} {field : Field} {separator value : Text} (hl : line ∈ lines)
    (hd : directive line = some (field, value)) (ne : value ≠ []) (hs : field.separator = some separator) :
    (Chart.read lines).Holds field separator value := by
  unfold Chart.read
  have keeps : ∀ (rest : List Text) (c : Chart), c.Holds field separator value → (rest.foldl Chart.with c).Holds field separator value := by
    intro rest
    induction rest with
    | nil => exact fun _ h => h
    | cons l rest ih =>
      intro c h
      refine ih _ ?_
      unfold Chart.with
      split
      · exact take_keeps hs h
      · exact h
  generalize ({} : Chart) = c
  induction lines generalizing c with
  | nil => simp at hl
  | cons l rest ih =>
    rcases List.mem_cons.1 hl with rfl | hl
    · refine keeps rest _ ?_
      simp only [Chart.with, hd]
      exact take_holds hs ne
    · exact ih hl _

theorem directive_written {field : Field} {value : Text} (tidy : trim value = value) :
    directive ("{".toList ++ field.tag ++ ": ".toList ++ value ++ "}".toList) = some (field, value) := by
  have whole : trim ("{".toList ++ field.tag ++ ": ".toList ++ value ++ "}".toList) = "{".toList ++ field.tag ++ ": ".toList ++ value ++ "}".toList := by
    refine trim_of_tidy ⟨fun c hc => ?_, fun c hc => ?_⟩
    · have : c = '{' := by simpa using hc.symm
      subst this; decide
    · have : c = '}' := by rw [List.getLast?_append] at hc; simpa using hc.symm
      subst this; decide
  have space : trim (' ' :: value) = value := by rw [trim_cons (by decide), tidy]
  simp only [directive, whole]
  have shape : "{".toList ++ field.tag ++ ": ".toList ++ value ++ "}".toList = '{' :: ((field.tag ++ ':' :: ' ' :: value) ++ ['}']) := by simp
  rw [shape]
  simp only [List.head?_cons, List.tail_cons, List.dropLast_concat]
  have last : ('{' :: ((field.tag ++ ':' :: ' ' :: value) ++ ['}'])).getLast? = some '}' := by
    rw [← List.cons_append, List.getLast?_concat]
  rw [last]
  have long : ('{' :: ((field.tag ++ ':' :: ' ' :: value) ++ ['}'])).length > 1 := by simp; omega
  simp only [long, and_true, ite_true]
  have name : (field.tag ++ ':' :: ' ' :: value).takeWhile (· ≠ ':') = field.tag := by cases field <;> simp [Field.tag]
  have rest : (field.tag ++ ':' :: ' ' :: value).dropWhile (· ≠ ':') = ':' :: ' ' :: value := by cases field <;> simp [Field.tag]
  rw [name, rest]
  simp only [List.drop_succ_cons, List.drop_zero, space]
  rw [ite_eq_right (by cases field <;> decide), show Field.named (trim field.tag) = some field by cases field <;> decide]; rfl

/-- What a chart is given is what it says once it is read. -/
theorem read_written {c : Chart} (h : c.Clean) : Chart.read c.written = c := by
  have hd (field : Field) (value : Text) (hv : c.get field = some value) :=
    directive_written (field := field) (h field value hv).1
  have ne (field : Field) (value : Text) (hv : c.get field = some value) := (h field value hv).2
  obtain ⟨a, b, d, e, f⟩ := c
  have h1 := hd .artist; have h2 := hd .composer; have h3 := hd .lyricist; have h4 := hd .copyright; have h5 := hd .number
  have n1 := ne .artist; have n2 := ne .composer; have n3 := ne .lyricist; have n4 := ne .copyright; have n5 := ne .number
  clear hd ne h
  simp only [Chart.get] at h1 h2 h3 h4 h5 n1 n2 n3 n4 n5
  unfold Chart.read
  cases a <;> cases b <;> cases d <;> cases e <;> cases f <;>
    simp_all [Chart.written, Chart.get, Chart.with, Chart.take, Chart.set, Field.separator]
