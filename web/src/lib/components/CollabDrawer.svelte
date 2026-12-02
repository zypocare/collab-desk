<script lang="ts">
  import LanguagePicker from "./LanguagePicker.svelte";
  import DeliverableTracker from "./DeliverableTracker.svelte";
  import LifecycleControls from "./LifecycleControls.svelte";
  import { ask, askNote } from "../confirm.svelte";
  import SchedulePost from "./SchedulePost.svelte";
  import { askAi } from "../ai";
  import { collabFacts } from "../ai";
  import CollabLink from "./CollabLink.svelte";
  import { money } from "../currency";
  import { tick, untrack } from "svelte";
  import { goto } from "$app/navigation";
  import { goBackOr } from "../back";
  import {
    byId,
    completeFollow,
    markPaid,
    markReceived,
    sendReport,
    saveBrand,
    setStage,
    studio,
    updateCollab,
  } from "../studio.svelte";
  import type { Collab, Stage } from "../types";
  import { copyText, ui } from "../ui.svelte";
  import {
    CATS,
    noPost,
    stageName,
    PAY_LABEL,
    plural,
    STAGES,
    TYPE_LABEL,
    USAGE,
    usageLabel,
    usageOption,
    diff,
    fmt,
    fmtTime,
    hasProduct,
    ships,
    hueOf,
    inr,
    isPaid,
    outstanding,
    overdue,
    stageIndex,
    delivText,
  } from "../util";
  import Icon from "./Icon.svelte";
  import RequestReveal from "./RequestReveal.svelte";
  import DealMoment from "./DealMoment.svelte";
  import { phone } from "../phone.svelte";
  import { toast } from "../ui.svelte";
  import { supabase } from "../supabase";
  import {
    captionStarter,
    nextStep,
    replySuggestions,
    suggestDates,
  } from "../suggest";
  import { rebookText, rebookWhatsApp } from "../rebook";
  import { openOutside } from "../native";
  import { savedFor } from "../savedReplies";
  import BriefEditor from "./BriefEditor.svelte";
  import ScriptSheet from "./ScriptSheet.svelte";
  import BrandRating from "./BrandRating.svelte";
  import CaseStudy from "./CaseStudy.svelte";
  import UsageRights from "./UsageRights.svelte";
  import SmartContractCard from "./SmartContractCard.svelte";
  import RightsCard from "./RightsCard.svelte";
  import { rightsRows } from "../rights";
  import ProductShipping from "./ProductShipping.svelte";
  import MessageThread from "./MessageThread.svelte";
  import { isRanked } from "../priority";
  import DecisionCard from "./DecisionCard.svelte";
  import Select from "./Select.svelte";
  import DatePicker from "./DatePicker.svelte";
  import {
    bestSlot,
    slotLabel,
    postingEvidence,
    timeLabel,
    timeOptions,
  } from "../postTime";
  import DraftPlayer from "./DraftPlayer.svelte";
  import CollabCosts from "./CollabCosts.svelte";
  import CollabFiles from "./CollabFiles.svelte";
  import { BRIEF_NEEDS, briefMissing } from "../content";
  import Mono from "./Mono.svelte";
  import QuoteDialog from "./QuoteDialog.svelte";
  import CollabPosts from "./CollabPosts.svelte";
  import { cleanPlaceLabel } from "../travel";
  import CollabTravel from "./CollabTravel.svelte";
  import LiveRecap from "./LiveRecap.svelte";
  import CollabCockpit from "./CollabCockpit.svelte";
  import { folds, openOnly } from "../folds";
  import {
    CHECKLIST,
    DRAFT_STATUS,
    QUOTE_STATUS,
    acceptedQuote,
    captionCheck,
    briefCheck,
    checklistMissing,
    clashes,
    latestDraft,
    payTerms,
    waLink,
  } from "../util";
  import {
    DRAFT_MAX_MB,
    cancelInvoice,
    recordPayment,
    reloadCollabs,
    setChecklist,
    setInvoiceFlags,
    setSomeday,
    shareDraft,
    recordDraftDecision,
    releaseDraft,
    withdrawQuote,
    type DraftProgress,
  } from "../studio.svelte";
  import {
    emailOk,
    errMessage,
    rel,
    todayIso,
    unreadFor,
    waShare,
  } from "../util";
  import type { Quote } from "../types";
  import {
    INVOICE_STATUS,
    KIND_LABEL,
    balanceDue,
    type Invoice,
  } from "../invoice";
  import InvoiceDialog from "./InvoiceDialog.svelte";
  import GoLiveSheet from "./GoLiveSheet.svelte";
  import PaymentDialog from "./PaymentDialog.svelte";
  import BrandTrust from "./BrandTrust.svelte";
  import DraftPrecheck from "./DraftPrecheck.svelte";
  import ReportDialog from "./ReportDialog.svelte";
  import { portal } from "../portal";
  import { asksToPay, block } from "../safety.svelte";

  // page: shown as its own full page (/studio/c/CODE) instead of a side drawer.
  // Full-page jump bar: only for sections this collab actually shows.
  const JUMPS = [
    ["sec-msg", "Messages"],
    ["sec-deal", "Deal"],
    ["sec-drafts", "Drafts"],
    ["sec-dates", "Dates"],
    ["sec-travel", "Travel"],
    ["sec-pay", "Payment"],
    ["sec-brand", "Brand"],
    ["sec-brief", "Brief"],
    ["sec-activity", "Activity"],
  ];
  let present = $state<string[]>([]);
  let { page = false }: { page?: boolean } = $props();
  // Full page: only the parts that matter at this stage; everything else one tap away.
  const FOCUS: Record<string, string[]> = {
    request: ["deal", "quote", "deliv", "brief", "contact", "travel"],
    negotiating: ["deal", "quote", "deliv", "brief", "contact", "travel"],
    confirmed: [
      "quote",
      "deliv",
      "product",
      "dates",
      "drafts",
      "pay",
      "brand",
      "brief",
      "rights",
      "travel",
    ],
    creating: [
      "deliv",
      "product",
      "dates",
      "drafts",
      "check",
      "link",
      "files",
      "brand",
      "brief",
      "rights",
      "travel",
    ],
    live: [
      "deliv",
      "check",
      "posts",
      "link",
      "pay",
      "dates",
      "files",
      "usage",
      "rights",
      "costs",
      "travel",
    ],
    wrapped: [
      "deliv",
      "pay",
      "posts",
      "link",
      "review",
      "costs",
      "files",
      "usage",
      "rights",
    ],
    paused: ["deliv", "dates", "pay", "activity", "travel"],
    cancelled: ["deliv", "pay", "costs", "activity"],
    declined: ["deal", "activity"],
  };
  let showAll = $state(false);
  let scriptOpen = $state(false);
  // Report or block the brand (the ⋯ menu), and a warning when a new request asks her to pay.
  let moreOpen = $state(false);
  let moreAt = $state({ top: 0, right: 0 });
  function openMore(e: MouseEvent) {
    const r = (e.currentTarget as HTMLElement).getBoundingClientRect();
    moreAt = { top: r.bottom + 6, right: Math.max(8, innerWidth - r.right) };
    moreOpen = !moreOpen;
  }
  let reportOpen = $state(false);
  // Pause and cancel live in the ⋯ menu; a request that isn't on yet only needs Decline.
  let life = $state<LifecycleControls | undefined>();
  async function blockBrand() {
    moreOpen = false;
    if (!c) return;
    const name = c.brand.name;
    if (
      !(await ask({
        title: `Block ${name}?`,
        body: "They can’t send you requests or messages. An open request moves to Declined. Unblock any time in Settings › Blocked.",
        ok: "Block",
        danger: true,
      }))
    )
      return;
    if (await block({ brand_id: c.brand_id }, name)) await reloadCollabs();
  }
  // Decline, with an optional note the brand sees in the email and on their request page.
  async function declineIt() {
    if (!c) return;
    const note = await askNote({
      title: `Decline ${c.brand.name}?`,
      body: c.notify_brand
        ? "The brand gets a polite email that you can’t take this on. You can reopen it later."
        : "It moves to Declined. You can reopen it later.",
      note: c.notify_brand ? "A note for the brand (optional)" : "",
      placeholder:
        "e.g. My calendar is full this month, but I’d love to work together later.",
      ok: "Decline",
      danger: true,
    });
    if (note === null || !c) return;
    if (note) await save("note_for_brand", note);
    changeStage("declined");
  }
  // Free AI: a caption (and shot list) in her voice, from the brief.
  let capBusy = $state(false);
  let shots = $state<string[]>([]);
  async function writeCaption() {
    if (!c) return;
    capBusy = true;
    try {
      const r = await askAi<{
        caption: string;
        hashtags: string[];
        shots: string[];
      }>("caption", {
        ...collabFacts(c, studio.settings),
        brief: c.brief,
        brief_details: c.brief_details,
        post: c.deliverables[0]?.kind ?? "Reel",
      });
      const tags = r.hashtags.filter((t) => !r.caption.includes(t)).join(" ");
      draftForm.caption = [r.caption, tags].filter(Boolean).join("\n\n");
      shots = r.shots;
    } catch (e) {
      toast((e as Error).message, "alert");
    }
    capBusy = false;
  }
  // Activity, newest first, grouped by day.
  const clock = (at: string) =>
    new Date(at).toLocaleTimeString("en-IN", {
      hour: "numeric",
      minute: "2-digit",
    });
  const actDays = $derived.by(() => {
    const out: {
      day: string;
      d: number;
      m: string;
      items: NonNullable<typeof c>["events"];
    }[] = [];
    for (const ev of c?.events ?? []) {
      const dt = new Date(ev.at);
      const day = dt.toDateString();
      const last = out[out.length - 1];
      if (last && last.day === day) last.items.push(ev);
      else
        out.push({
          day,
          d: dt.getDate(),
          m: dt.toLocaleDateString("en-IN", { month: "short" }),
          items: [ev],
        });
    }
    return out;
  });
  const sh = (k: string) =>
    !page || showAll || (FOCUS[c?.stage ?? ""] ?? []).includes(k);
  // Phone page: the stage and the next step stay open; every other part is a grouped row that opens as a sheet (folds.ts).
  // A jump link opens the part it goes to.
  const openSec = (id: string) => {
    const sec = document.getElementById(id);
    if (sec?.classList.contains("fold")) openOnly(sec);
    else sec?.classList.add("open");
  };
  // Live or wrapped, on its own page: the recap (results, journey, pieces, money) leads; its links open the
  // section they're about (a part in its own component is found inside its wrapper), as a sheet on a phone.
  function jump(id: string) {
    const el = document.getElementById(id);
    const sec = el?.matches("section")
      ? el
      : el?.querySelector<HTMLElement>("section.sec");
    if (sec?.classList.contains("fold")) return openOnly(sec);
    sec?.classList.add("open");
    sec?.querySelector(":scope > h3")?.setAttribute("aria-expanded", "true");
    (sec ?? el)?.scrollIntoView({ behavior: "smooth", block: "start" });
  }
  const sums = $derived.by(() => {
    if (!c) return {} as Record<string, string>;
    const lastMsg = c.messages[c.messages.length - 1];
    const n = unreadFor(c);
    const dr = c.drafts[c.drafts.length - 1];
    const open = c.invoices.filter(
      (i) => i.status === "sent" || i.status === "partly_paid",
    );
    return {
      msg: n
        ? `${n} new`
        : lastMsg
          ? lastMsg.body.replace(/\s+/g, " ").slice(0, 60)
          : "No messages yet",
      deal: [TYPE_LABEL[c.type], isPaid(c) && c.fee ? inr(c.fee) : "", c.usage]
        .filter(Boolean)
        .join(" · "),
      quote: quote ? QUOTE_STATUS[quote.status].label : "None yet",
      dates:
        [
          c.draft_date ? `Draft ${fmt(c.draft_date)}` : "",
          c.live_date ? `live ${fmt(c.live_date)}` : "",
        ]
          .filter(Boolean)
          .join(" · ") || "Not set",
      travel:
        c.shoot_mode === "location"
          ? [
              cleanPlaceLabel(c.venue_address || c.venue_name || "") ||
                "On-location",
              c.travel_km ? `${c.travel_km} km` : "",
            ]
              .filter(Boolean)
              .join(" · ")
          : "At home",
      drafts: dr
        ? `${c.drafts.length} sent · ${dr.status === "approved" ? "approved" : dr.status === "changes" ? "changes asked" : "waiting"}`
        : "None yet",
      check: `${CHECKLIST.length - checklistMissing(c).length} of ${CHECKLIST.length} done`,
      pay: open.length
        ? `${open.length} open · ${inr(outstanding(c))} to come`
        : c.pay_status === "paid"
          ? "Paid"
          : c.invoices.length
            ? `${c.invoices.length} invoice${c.invoices.length === 1 ? "" : "s"}`
            : "No invoice yet",
      brief:
        (c.brief || "").replace(/\s+/g, " ").slice(0, 60) || "No brief yet",
      contact: c.contact_name || c.contact_email || "Not added",
      act: `${c.events.length} update${c.events.length === 1 ? "" : "s"}`,
    } as Record<string, string>;
  });
  $effect(() => {
    if (!page) return;
    void c?.id;
    void c?.stage;
    void c?.type;
    void showAll;
    tick().then(
      () =>
        (present = JUMPS.map(([id]) => id).filter(
          (id) => document.getElementById(id)?.offsetParent,
        )),
    );
  });
  const c = $derived(byId(ui.openCollab));
  const canDecline = $derived(
    !!c &&
      (c.stage === "request" || c.stage === "negotiating") &&
      !["paid", "invoiced", "advance"].includes(c.pay_status),
  );
  const canPause = $derived(
    !!c &&
      studio.me?.team_role !== "accountant" &&
      !canDecline &&
      ![
        "paused",
        "cancelled",
        "wrapped",
        "declined",
        "request",
        "negotiating",
      ].includes(c.stage),
  );
  const canCancel = $derived(
    !!c &&
      studio.me?.team_role !== "accountant" &&
      !["cancelled", "wrapped", "declined"].includes(c.stage),
  );
  const scam = $derived(
    !!c &&
      ["request", "negotiating"].includes(c.stage) &&
      asksToPay(
        c.brief,
        JSON.stringify(c.brief_details ?? {}),
        c.note_for_brand,
      ),
  );
  // Phones: short stage names so the six labels fit side by side.
  const SHORT_STAGE: Record<string, string> = {
    request: "New",
    negotiating: "Talks",
    confirmed: "Agreed",
    creating: "Creating",
    live: "Live",
    wrapped: "Done",
  };
  const clashList = $derived(
    c
      ? clashes(
          c,
          studio.collabs,
          studio.settings?.competitor_window_days ?? 14,
          studio.notes,
        )
      : [],
  );
  const quote = $derived(c?.quotes[0]);
  const agreed = $derived(c ? acceptedQuote(c) : undefined);
  const lastDraft = $derived(c ? latestDraft(c) : undefined);
  const roundsIncluded = $derived(agreed?.revision_rounds ?? null);
  const capCheck = $derived(
    c && lastDraft?.caption
      ? captionCheck(lastDraft.caption, c.brand.instagram)
      : null,
  );

  // An accepted quote with an advance and no advance invoice yet: ask for it (with GST when she charges it).
  const advanceDue = $derived.by(() => {
    const q = c
      ? [...c.quotes].sort((a, b) => b.version - a.version)[0]
      : undefined;
    if (
      !c ||
      !q ||
      q.status !== "accepted" ||
      q.advance_pct <= 0 ||
      q.advance_pct >= 100
    )
      return 0;
    if (
      c.invoices.some(
        (i) => i.status !== "cancelled" && i.status !== "draft",
      ) ||
      ["advance", "paid"].includes(c.pay_status)
    )
      return 0;
    if (c.stage === "live" || c.stage === "wrapped") return 0;
    const k =
      studio.settings?.gst_registered && (q.currency ?? "INR") === "INR"
        ? 1 + (studio.settings?.gst_rate || 18) / 100
        : 1;
    return Math.round((((c.fee || q.total) * q.advance_pct) / 100) * k);
  });
  const advanceWaiting = $derived(
    !!c &&
      !["advance", "paid"].includes(c.pay_status) &&
      !c.invoices.some((i) => i.kind === "advance" && i.status === "paid"),
  );
  let quoteOpen = $state<{
    base?: Quote;
    editing: boolean;
    preset?: { advance_pct: number };
  } | null>(null);

  // Phone moments: a new request opens as a sealed card (once per request on this phone), and an accepted
  // quote gets its "It's a deal" sheet (once per quote, within a week of the yes).
  const mark = (k: string) => {
    try {
      localStorage.setItem(k, "1");
    } catch {
      /* storage blocked */
    }
  };
  const marked = (k: string) => {
    try {
      return localStorage.getItem(k) === "1";
    } catch {
      return true;
    }
  };
  let reveal = $state(false);
  let deal = $state<Quote | null>(null);
  $effect(() => {
    const id = c?.id,
      stage = c?.stage,
      got = c?.received_on;
    if (!page || !phone.on || !id) return;
    untrack(() => {
      const fresh = !!got && Date.now() - new Date(got).getTime() < 30 * 864e5;
      reveal = stage === "request" && fresh && !marked(`mc-seal-${id}`);
    });
  });
  $effect(() => {
    const q = c?.quotes[0];
    if (!page || !phone.on || !q || q.status !== "accepted") return;
    untrack(() => {
      const recent =
        !!q.responded_at &&
        Date.now() - new Date(q.responded_at).getTime() < 7 * 864e5;
      if (recent && !marked(`mc-deal-${q.id}`)) deal = q;
    });
  });
  function endReveal() {
    if (c) mark(`mc-seal-${c.id}`);
    reveal = false;
  }
  function endDeal() {
    if (deal) mark(`mc-deal-${deal.id}`);
    deal = null;
  }
  let invoiceOpen = $state<{ editing?: Invoice } | null>(null);
  // Going live (the post, the checklist, the invoice) or just the invoice, in one guided sheet.
  let liveOpen = $state<"live" | "invoice" | null>(null);
  let paymentOpen = $state<Invoice | null>(null);
  const issuedInvoices = $derived(
    c
      ? c.invoices.filter(
          (i) => i.status !== "draft" && i.status !== "cancelled",
        )
      : [],
  );
  let confirmLive = $state(false);
  let draftForm = $state<{
    link: string;
    caption: string;
    note: string;
    sent_via: "miracle" | "whatsapp" | "instagram";
  }>({ link: "", caption: "", note: "", sent_via: "miracle" });
  let changeDraftId = $state<string | null>(null);
  let changeNote = $state("");
  let decisionBusy = $state(false);
  const viaLabel = (v?: string) =>
    v === "whatsapp"
      ? "WhatsApp"
      : v === "instagram"
        ? "Instagram DM"
        : v === "email"
          ? "Email"
          : "";
  let draftFile = $state<File | null>(null);
  let draftBusy = $state(false);
  let showOld = $state(false);

  $effect(() => {
    void ui.openCollab;
    confirmLive = false;
    quoteOpen = null;
    draftForm = { link: "", caption: "", note: "", sent_via: "miracle" };
    changeDraftId = null;
    changeNote = "";
  });

  let draftProg = $state<DraftProgress | null>(null);
  let draftStop: AbortController | null = null;
  async function sendDraft(e: SubmitEvent) {
    e.preventDefault();
    if (!c) return;
    draftBusy = true;
    draftStop = new AbortController();
    const ok = await shareDraft(
      c,
      draftForm,
      draftForm.sent_via === "miracle" ? draftFile : null,
      (p) => (draftProg = p),
      draftStop.signal,
    );
    draftBusy = false;
    draftProg = null;
    if (ok) {
      draftForm = { link: "", caption: "", note: "", sent_via: "miracle" };
      changeDraftId = null;
      changeNote = "";
      draftFile = null;
    }
  }
  const open = $derived(!!c);
  const si = $derived(c ? stageIndex(c.stage) : 0);
  const balance = $derived(c ? Math.max(0, c.fee - c.pay_received) : 0);

  let fresh = $state(false);
  let closeBtn = $state<HTMLButtonElement>();
  let lastFocus: Element | null = null;
  let prevId: string | null = null;

  $effect(() => {
    const id = ui.openCollab;
    if (id && id !== prevId) {
      lastFocus = document.activeElement;
      fresh = true;
      setTimeout(() => (fresh = false), 1100);
      if (!page) {
        document.body.style.overflow = "hidden";
        tick().then(() =>
          setTimeout(() => closeBtn?.focus({ preventScroll: true }), 80),
        );
      }
    }
    if (!id && prevId && !page) {
      document.body.style.overflow = "";
      if (lastFocus instanceof HTMLElement && document.contains(lastFocus))
        lastFocus.focus({ preventScroll: true });
    }
    prevId = id;
  });

  function close() {
    ui.openCollab = null;
    if (page) goBackOr("/studio/collabs", true);
  }

  type Field = Exclude<
    keyof Collab,
    "id" | "brand" | "deliverables" | "events"
  >;
  function save(field: Field, value: unknown) {
    if (!c) return;
    const patch = { [field]: value } as Partial<Collab>;
    if (
      field === "fee" &&
      c.pay_status === "paid" &&
      !issuedInvoices.length &&
      Number(c.pay_received) === Number(c.fee)
    ) {
      patch.pay_received = Number(value) || 0;
      toast(`Received updated to ${inr(Number(value) || 0)} too`, "check");
    }
    updateCollab(c.id, patch);
  }
  // Paid by hand, but what was received doesn't match the fee (e.g. a typo while importing).
  const payMismatch = $derived(
    !!c &&
      c.type !== "barter" &&
      c.pay_status === "paid" &&
      !issuedInvoices.length &&
      Number(c.pay_received) !== Number(c.fee),
  );
  let editPay = $state(false);
  // Brief edits come in bursts (one field after another): save the whole brief once, a moment later.
  let briefTimer: ReturnType<typeof setTimeout> | undefined;
  function saveBrief(v: Collab["brief_details"]) {
    clearTimeout(briefTimer);
    briefTimer = setTimeout(() => save("brief_details", v), 400);
  }
  const num = (e: Event) =>
    Math.max(0, Number((e.currentTarget as HTMLInputElement).value) || 0);
  const val = (e: Event) => (e.currentTarget as HTMLInputElement).value;

  async function changeStage(s: Stage, force = false) {
    if (!c) return;
    // Going live with the disclosure checklist incomplete needs confirmation.
    // On mobile cockpit (where the inline Stage section is hidden), show the confirmation dialog directly.
    if (s === "live" && !force && checklistMissing(c).length) {
      const missing = checklistMissing(c);
      if (sheets) {
        const ok = await ask({
          title: "The posting checklist isn't finished",
          body: `Still unchecked: ${missing.join(" · ")}. Move this collab to Live anyway?`,
          ok: "Move to Live anyway",
          cancel: "Not yet",
        });
        if (!ok) return;
      } else {
        confirmLive = true;
        return;
      }
    }
    confirmLive = false;
    // Wrapping up with money still to come: ask first.
    if (
      s === "wrapped" &&
      isPaid(c) &&
      c.pay_status !== "paid" &&
      outstanding(c) > 0
    ) {
      const ok = await ask({
        title: `${inr(outstanding(c))} not paid yet`,
        body: "Wrap it up anyway? Unpaid invoices keep their reminders, but anything not invoiced yet is easy to forget.",
        ok: "Wrap anyway",
        cancel: "Not yet",
      });
      if (!ok) return;
    }
    await setStage(c, s);
  }

  // ---- next step: one button that moves the collab forward ----
  // Someday: nothing to push until she brings it back.
  const next = $derived(c && !c.someday ? nextStep(c, studio.settings) : null);
  // Live or wrapped, on its own page: the recap (LiveRecap) leads, in place of the next step and the open stage bar.
  const recap = $derived(
    page && !!c && (c.stage === "live" || c.stage === "wrapped"),
  );
  // Phone page: the parts open as sheets with their own simpler layout (pieces, payment, dates).
  const sheets = $derived(page && phone.on);
  let byHand = $state(false);
  // A date with its year when it isn't this year's (a preferred date typed a year out shows as such).
  const fmtY = (d: string) =>
    `${fmt(d)}${d.slice(0, 4) !== String(new Date().getFullYear()) ? ` ${d.slice(0, 4)}` : ""}`;
  // The shoot is done: editing comes next (a shoot day that has passed no longer shows as late).
  async function shotDone() {
    if (!c) return;
    await updateCollab(c.id, { shot_at: new Date().toISOString() });
    if (c.stage === "confirmed") await changeStage("creating");
    toast("Shoot done. Next: edit and send the draft", "film");
  }
  // Book again on WhatsApp: sending it counts as the offer (no email after it, and the discount starts today).
  async function rebookSent() {
    if (!c) return;
    await updateCollab(c.id, { rebook_sent_at: new Date().toISOString() });
    toast("Book again sent: their next collab books in a minute", "send");
  }
  const dates = $derived(
    c && studio.settings
      ? suggestDates(c, studio.settings, studio.collabs)
      : null,
  );
  const best = $derived(bestSlot(studio.media));
  const missingBrief = $derived(c ? briefMissing(c) : []);
  let askBusy = $state(false);
  async function askBrief() {
    if (!c) return;
    askBusy = true;
    const { data, error } = await supabase.rpc("ask_brief", { p_collab: c.id });
    askBusy = false;
    if (error) return toast(`Couldn't send: ${errMessage(error)}`, "alert");
    toast(
      data
        ? `Asked ${c.contact_name || c.brand.name} for the missing details`
        : "Nothing missing to ask for",
      data ? "send" : "check",
    );
    await reloadCollabs();
  }
  async function scrollTo(id: string, focus?: string) {
    if (sheets) {
      showAll = true;
      await tick();
      const el = document.getElementById(id);
      const sec = el?.matches("section.sec")
        ? el
        : el?.querySelector<HTMLElement>("section.sec");
      if (sec) openOnly(sec);
      else openSec(id);
      if (focus)
        setTimeout(
          () => (document.querySelector(focus) as HTMLElement | null)?.focus(),
          250,
        );
      return;
    }
    await tick();
    document
      .getElementById(id)
      ?.scrollIntoView({ behavior: "smooth", block: "start" });
    if (focus)
      setTimeout(
        () => (document.querySelector(focus) as HTMLElement | null)?.focus(),
        350,
      );
  }
  async function sendMessage(body: string) {
    if (!c) return;
    const { error } = await supabase
      .from("collab_messages")
      .insert({ collab_id: c.id, sender: "creator", body });
    if (error) return toast(`Couldn't send: ${error.message}`, "alert");
    toast("Message sent", "send");
    scrollTo("sec-msg");
  }
  async function runNext(key: string) {
    if (!c) return;
    const first = brandGreeting(c);
    const me = (studio.settings?.display_name ?? "").split(" ")[0];
    const q = c.quotes[0];
    const openInv = c.invoices.find(
      (i) => i.status === "sent" || i.status === "partly_paid",
    );
    switch (key) {
      case "reply":
        return scrollTo("sec-msg", ".drawer .th-box textarea");
      case "quote":
        quoteOpen = { editing: false };
        return;
      case "revise-quote":
        quoteOpen = { base: q, editing: false };
        return;
      case "confirm":
        return changeStage("confirmed");
      case "nudge":
        return sendMessage(
          `Hi ${first}, just checking in on the quote I sent for ${c.code}. Happy to adjust anything if needed! ${me}`,
        );
      case "ask-product":
        return sendMessage(
          `Hi ${first}, we're all set for ${c.code}! Please ship the product using the address on your request page and add the tracking number there. ${me}`,
        );
      case "received":
        return markReceived(c);
      case "shot":
        return shotDone();
      case "dates":
        if (dates) {
          await updateCollab(c.id, {
            draft_date: dates.draft,
            live_date: dates.live,
          });
          toast("Dates set", "cal");
        }
        return scrollTo("sec-dates");
      case "start":
        return changeStage("creating");
      case "share-draft":
        return scrollTo("sec-drafts", "#dr-link");
      case "go-live":
        liveOpen = "live";
        return;
      case "invoice":
        liveOpen = "invoice";
        return;
      case "paid":
        if (openInv) paymentOpen = openInv;
        else markPaid(c);
        return;
      case "report": {
        const r = c.reports.find((x) => x.status === "ready");
        if (r) sendReport(r);
        return;
      }
      case "rebook-wa":
        if (studio.settings) {
          openOutside(rebookWhatsApp(c, studio.settings));
          await rebookSent();
        }
        return;
    }
  }
  // A card's next-step button opens the panel and runs the action here.
  $effect(() => {
    if (c && ui.pendingNext) {
      const k = ui.pendingNext;
      ui.pendingNext = null;
      setTimeout(() => runNext(k), 250);
    }
  });

  // The brand's private tracking link: no sign-in to see where things stand.
  const trackUrl = (x: Collab) =>
    `${(studio.settings?.site_url ?? location.origin).replace(/\/$/, "")}/t/${x.track_token}`;
  function brandGreeting(x: Collab) {
    const raw = (x.contact_name ?? "").trim();
    const first = raw.split(/\s+/)[0] ?? "";
    const me =
      (studio.settings?.display_name ?? "")
        .trim()
        .split(/\s+/)[0]
        ?.toLowerCase() ?? "";
    if (!first || (me && first.toLowerCase() === me))
      return `${x.brand.name} team`;
    return first;
  }
  function statusMessage(x: Collab) {
    const name = (studio.settings?.display_name ?? "").split(" ")[0];
    return `Hi ${brandGreeting(x)}! You can follow our collaboration (${x.code}) here any time, no sign-up needed: ${trackUrl(x)}\n${name}`;
  }
  let trackBusy = $state(false);
  async function emailTrack(x: Collab) {
    trackBusy = true;
    const { data, error } = await supabase.rpc("send_track_links", {
      p_ids: [x.id],
      p_notify: true,
    });
    trackBusy = false;
    if (error) return toast(`Couldn't send: ${errMessage(error)}`, "alert");
    toast(
      (data as { sent: number }).sent
        ? `Tracking link emailed to ${x.contact_email}. Status emails are on.`
        : "Add their email first",
      (data as { sent: number }).sent ? "send" : "alert",
    );
    reloadCollabs();
  }
</script>

<svelte:window
  onkeydown={(e) =>
    e.key === "Escape" &&
    !page &&
    open &&
    !ui.newCollab &&
    !quoteOpen &&
    !invoiceOpen &&
    !paymentOpen &&
    close()}
/>

{#snippet drow(
  id: string,
  label: string,
  iso: string | null | undefined,
  hue: string,
  tag: string,
  extra: string,
  set: (v: string) => void,
)}
  {@const d = iso ? new Date(`${iso.slice(0, 10)}T00:00:00`) : null}
  <div class="dl-r">
    <span class="dl-leaf" class:none={!d} style="--h:{hue}" aria-hidden="true">
      <em>
        {d ? d.toLocaleDateString("en-IN", { month: "short" }) : "Set"}
      </em><b>{d ? d.getDate() : "+"}</b>
    </span>
    <span class="dl-t">
      <b>{label}</b><small>
        {d
          ? [d.toLocaleDateString("en-IN", { weekday: "short" }), extra]
              .filter(Boolean)
              .join(" · ")
          : "Tap to set a date"}
      </small>
    </span>
    {#if tag}<span class="dl-tag">{tag}</span>{:else}<Icon name="chevR" />{/if}
    <DatePicker
      {id}
      class="dl-pick"
      ariaLabel="{label}: change the date"
      value={iso}
      onchange={set}
    />
  </div>
{/snippet}

{#if !page}<div
    class="scrim"
    class:on={open}
    role="presentation"
    onclick={close}
  ></div>{/if}
<aside
  class="drawer"
  class:as-page={page}
  class:on={open}
  class:fresh
  aria-label="Collab details"
  aria-hidden={!open}
  inert={!open}
>
  {#if c}
    <header class="dr-h" style="--hue:var(--m{hueOf(c.brand.name)})">
      <Mono name={c.brand.name} size="lg" />
      <div class="dr-t">
        <input
          class="title-inp"
          value={c.brand.name}
          aria-label="Brand name"
          autocomplete="off"
          onchange={(e) => {
            const v = val(e).trim();
            if (!v || !c) return;
            // Two brands with the same name get mixed up everywhere (stats, pitches, search).
            const twin = studio.brands.find(
              (b) =>
                b.id !== c!.brand_id &&
                b.name.trim().toLowerCase() === v.toLowerCase(),
            );
            if (twin) {
              toast(
                `You already have a brand called ${twin.name}. Use a different name, or add this collab to that brand.`,
                "alert",
              );
              (e.currentTarget as HTMLInputElement).value = c.brand.name;
              return;
            }
            saveBrand(c.brand_id, { name: v });
          }}
        />
        <div class="dr-sub">
          <span class="id">{c.code}</span>{#if c.via_agency}
            · <span class="via">via {c.via_agency}</span>{/if} · {TYPE_LABEL[
            c.type
          ]} · received {fmt(
            c.received_on,
          )}{#if c.referred_by && studio.brands.find((b) => b.id === c.referred_by)}
            · <span class="ref-by">
              <Icon name="users" />Referred by {studio.brands.find(
                (b) => b.id === c.referred_by,
              )?.name}
            </span>{/if}
        </div>
        <BrandTrust
          {c}
          onquote={() =>
            (quoteOpen = {
              base: quote,
              editing: false,
              preset: { advance_pct: 50 },
            })}
        />
      </div>
      <button
        class="icon-btn dr-more-btn"
        onclick={openMore}
        aria-label="More"
        aria-expanded={moreOpen}
      >
        <Icon name="more" />
      </button>
      <button
        class="icon-btn"
        onclick={close}
        aria-label={page ? "Back" : "Close"}
        bind:this={closeBtn}
      >
        <Icon name={page ? "back" : "x"} />
      </button>
    </header>

    {#if reveal && c}
      <RequestReveal
        {c}
        onclose={endReveal}
        onquote={() => (endReveal(), (quoteOpen = { editing: false }))}
        ondecline={() => (endReveal(), declineIt())}
      />
    {/if}
    {#if deal && c}
      <DealMoment
        {c}
        q={deal}
        advance={advanceDue}
        onclose={endDeal}
        onadvance={() => (endDeal(), (invoiceOpen = {}))}
      />
    {/if}
    <div
      class="dr-b"
      class:has-cockpit={page && phone.on}
      use:folds={page && phone.on}
    >
      {#if scam}
        <div class="dr-scam" role="alert">
          <Icon name="alert" />
          <span>
            <b>This brand is asking you to pay</b><small>
              Real brands never ask creators for a fee to get work. Don't pay.
              Report them so we can check.
            </small>
          </span>
          <button class="btn sm" onclick={() => (reportOpen = true)}>
            Report
          </button>
        </div>
      {/if}
      {#if page}
        <!-- Full page: jump straight to a part of the collab. -->
        <nav class="cx-nav" aria-label="Jump to">
          {#each JUMPS.filter( ([id]) => present.includes(id), ) as [id, label] (id)}
            <a
              href="#{id}"
              onclick={(e) => {
                e.preventDefault();
                openSec(id);
                document
                  .getElementById(id)
                  ?.scrollIntoView({ behavior: "smooth", block: "start" });
              }}
            >
              {label}
            </a>
          {/each}
        </nav>
      {/if}
      {#if page && phone.on && c}
        <CollabCockpit
          {c}
          next={next ?? null}
          {canCancel}
          onstage={(st) => changeStage(st)}
          oncancel={() => life?.open("cancelled")}
          onresume={() => life?.resumeNow()}
          onrunnext={(k) => runNext(k)}
          onopen={(id) => {
            showAll = true;
            tick().then(() => {
              const el = document.getElementById(id);
              const sec = el?.matches("section.sec")
                ? el
                : el?.querySelector<HTMLElement>("section.sec");
              if (sec) openOnly(sec);
              else openSec(id);
            });
          }}
        />
      {/if}
      {#if recap && c}<LiveRecap
          {c}
          onopen={jump}
          onpay={(inv) => (paymentOpen = inv)}
          oninvoice={() => (invoiceOpen = {})}
        />{/if}
      {#if next && !recap}
        <div class="next-bar">
          <span class="nb-ic"><Icon name={next.icon} /></span>
          <div><small>Next step</small><b>{next.hint}</b></div>
          <button class="btn grad" onclick={() => runNext(next.key)}>
            <Icon name={next.icon} />{next.label}
          </button>
        </div>
      {/if}
      <section class="sec" data-open={recap ? undefined : true}>
        <h3>
          Stage {#if c.stage === "declined"}<span class="danger">
              Declined
            </span>{/if}
        </h3>
        {#if c.someday}
          <!-- Someday: might happen, no date yet. Out of Today and the reminders until she brings it back, or
					     the day she picked to check back comes. -->
          <div class="sd-card">
            <div class="sd-h">
              <span class="sd-ic"><Icon name="clock" /></span><span>
                <b>Kept for someday</b><small>
                  {c.someday_on
                    ? `You'll be reminded to check back ${fmt(c.someday_on)}.`
                    : "No date yet. It stays out of Today and your reminders until you bring it back."}
                </small>
              </span>
            </div>
            <div class="sd-when" role="group" aria-label="When to check back">
              {#each [[30, "In a month"], [90, "In 3 months"]] as const as [n, l] (n)}
                <button
                  class="sd-chip"
                  class:on={c.someday_on === rel(n)}
                  aria-pressed={c.someday_on === rel(n)}
                  onclick={() => setSomeday(c!, true, rel(n))}
                >
                  {l}
                </button>
              {/each}
              <label
                class="sd-chip sd-date"
                class:on={!!c.someday_on &&
                  ![30, 90].some((n) => c!.someday_on === rel(n))}
              >
                <Icon name="cal" /><span class="sr">
                  Pick a day to check back
                </span><input
                  type="date"
                  value={c.someday_on ?? ""}
                  min={todayIso()}
                  onchange={(e) => setSomeday(c!, true, val(e) || null)}
                />
              </label>
              {#if c.someday_on}<button
                  class="sd-chip"
                  onclick={() => setSomeday(c!, true, null)}
                >
                  No date
                </button>{/if}
            </div>
            <button
              class="btn sm primary"
              onclick={() => setSomeday(c!, false)}
            >
              <Icon name="refresh" />Bring it back
            </button>
          </div>
        {:else if !["declined", "paused", "cancelled"].includes(c.stage)}
          <div class="sh" style="--p:{si / 5}">
            <div class="sh-track"><i></i></div>
            {#each STAGES as s, i (s.id)}
              <button
                class="sh-step st-{s.id}"
                class:past={i < si}
                class:on={i === si}
                aria-pressed={i === si}
                onclick={() => changeStage(s.id)}
              >
                <span class="sh-dot">
                  {#if i < si}<Icon name="check" />{/if}
                </span><span class="sh-l">
                  <span class="sh-full">{stageName(c, s.id)}</span><span
                    class="sh-short"
                    aria-hidden="true"
                  >
                    {SHORT_STAGE[s.id]}
                  </span>
                </span>
              </button>
            {/each}
          </div>
        {/if}
        {#if confirmLive}
          <div class="warn-box">
            <b>The posting checklist isn't finished</b>
            <ul>
              {#each checklistMissing(c) as m (m)}<li>{m}</li>{/each}
            </ul>
            <div class="row">
              <button class="btn sm" onclick={() => (confirmLive = false)}>
                Not yet
              </button><button
                class="btn sm primary"
                onclick={() => changeStage("live", true)}
              >
                Move to Live anyway
              </button>
            </div>
          </div>
        {/if}
        {#each clashList as cl (cl.other.id)}
          <div class="warn-box">
            <b>
              <Icon name="alert" />Possible clash with {cl.other.brand.name}
            </b>
            <span>
              {cl.reason[0].toUpperCase() + cl.reason.slice(1)}.
              <button class="lnk" onclick={() => (ui.openCollab = cl.other.id)}>
                Open it
              </button>
            </span>
          </div>
        {/each}
        {#if canDecline}
          <div class="sd-acts">
            {#if !c.someday}<button
                class="btn sm"
                title="Might happen, no date yet: keep it out of Today and your reminders"
                onclick={() => setSomeday(c!, true)}
              >
                <Icon name="clock" />Keep for someday
              </button>{/if}
            <button class="btn sm ghost danger" onclick={declineIt}>
              <Icon name="x" />Decline this request
            </button>
          </div>
        {:else if c.stage === "declined"}
          <p class="hint" style="margin:0 0 10px">
            The brand sees this request as "Not going ahead".
          </p>
          <button class="btn sm" onclick={() => changeStage("request")}>
            <Icon name="refresh" />Reopen request
          </button>
        {/if}
        <LifecycleControls {c} bind:this={life} />
      </section>

      {#if isRanked(c)}<DecisionCard {c} />{/if}

      <section data-g="brand" data-ic="chat" class="sec" id="sec-msg">
        <h3 data-sum={sums.msg}>
          Messages{#if c.contact_name}<small class="sec-sub">
              with {c.contact_name}
            </small>{/if}
        </h3>
        {#if page}
          {@const lastMsg = c.messages[c.messages.length - 1]}
          <!-- Phones: the chat opens on its own screen. -->
          <a class="m-open-chat" href="/studio/inbox/{c.code}">
            <Mono name={c.brand.name} />
            <span>
              <b>{c.contact_name || c.brand.name}</b><small>
                {lastMsg
                  ? `${lastMsg.sender === "creator" ? "You: " : ""}${lastMsg.body}`
                  : "No messages yet. Say hello."}
              </small>
            </span>
            <span class="btn sm primary">Message</span>
          </a>
        {/if}
        {#key c.id}
          <MessageThread
            collabId={c.id}
            side="creator"
            otherName={c.contact_name || c.brand.name}
            avatar={c.brand.name}
            quick={studio.settings
              ? [
                  ...savedFor(c, studio.settings),
                  ...replySuggestions(c, studio.settings),
                ]
              : []}
            facts={collabFacts(c, studio.settings)}
            collab={c}
          />
        {/key}
      </section>

      <section
        data-g="money"
        data-ic="deal"
        class="sec"
        id="sec-deal"
        hidden={!sh("deal")}
      >
        <h3 data-sum={sums.deal}>Deal</h3>
        <div class="fields">
          <div class="f">
            <label for="f-type">Type</label>
            <Select
              id="f-type"
              value={c.type as string}
              options={Object.entries(TYPE_LABEL).map(([v, l]) => ({
                value: v,
                label: l,
              }))}
              onchange={(v) => save("type", v)}
            />
          </div>
          <div class="f">
            <label for="f-usage">Usage rights</label>
            <Select
              id="f-usage"
              value={c.usage}
              options={[
                ...USAGE,
                ...(USAGE.includes(c.usage) ? [] : [c.usage]),
              ].map((u) => ({ value: u, label: usageOption(u) }))}
              onchange={(v) => save("usage", v)}
            />
          </div>
          {#if (studio.settings?.content_languages ?? []).length}
            <div class="f span2">
              <span class="lbl-t">Content language</span>
              <LanguagePicker
                label="Content language"
                options={studio.settings?.content_languages ?? []}
                value={c.content_language
                  ? c.content_language.split("+").map((x) => x.trim())
                  : []}
                onchange={(v) => save("content_language", v.join(" + "))}
              />
            </div>
          {/if}
          {#if isPaid(c)}
            <div class="f">
              <label for="f-fee">Fee agreed</label>
              <div class="pre">
                <span>₹</span><input
                  class="inp num"
                  id="f-fee"
                  type="number"
                  inputmode="numeric"
                  min="0"
                  value={c.fee || ""}
                  onchange={(e) => save("fee", num(e))}
                />
              </div>
            </div>
          {/if}
          {#if hasProduct(c)}
            <div class="f">
              <label for="f-kind">What they give</label>
              <Select
                id="f-kind"
                value={c.barter_kind ?? "product"}
                options={[
                  { value: "product", label: "A product (shipped)" },
                  {
                    value: "experience",
                    label: "An experience (stay, meal, event)",
                  },
                ]}
                onchange={(v) => save("barter_kind", v)}
              />
            </div>
            <div class="f">
              <label for="f-value">
                {c.barter_kind === "experience" ? "Its value" : "Product value"}
              </label>
              <div class="pre">
                <span>₹</span><input
                  class="inp num"
                  id="f-value"
                  type="number"
                  inputmode="numeric"
                  min="0"
                  value={c.product_value || ""}
                  onchange={(e) => save("product_value", num(e))}
                />
              </div>
            </div>
            <div class="f span2">
              <label for="f-product">
                {c.barter_kind === "experience" ? "The experience" : "Product"}
              </label>
              <input
                class="inp"
                id="f-product"
                value={c.product}
                placeholder={c.barter_kind === "experience"
                  ? "e.g. Dinner for two, 1-night stay"
                  : "What the brand is sending"}
                onchange={(e) => save("product", val(e))}
              />
            </div>
          {/if}
          <div class="f">
            <label for="f-cat">Category</label>
            <Select
              id="f-cat"
              value={c.brand.category}
              options={CATS.map((cat) => ({ value: cat, label: cat }))}
              onchange={(v) => c && saveBrand(c.brand_id, { category: v })}
            />
          </div>
          <div class="f">
            <label for="f-agency">
              Through an agency <span class="hint">(optional)</span>
            </label>
            <input
              class="inp"
              id="f-agency"
              value={c.via_agency ?? ""}
              placeholder="Agency name"
              onchange={(e) => save("via_agency", val(e).trim())}
            />
          </div>
          <div class="f">
            <label for="f-handle">Brand Instagram</label>
            <div class="pre">
              <span>@</span><input
                class="inp"
                id="f-handle"
                value={c.brand.instagram}
                onchange={(e) =>
                  saveBrand(c.brand_id, {
                    instagram: val(e).replace(/^@/, ""),
                  })}
              />
            </div>
          </div>
        </div>
        {#if c.preferred_live}<p class="hint" style="margin-top:12px">
            Brand's preferred go-live date: {fmt(c.preferred_live)}
          </p>{/if}
      </section>

      <div
        data-g="money"
        data-ic="shield"
        class="sec-wrap"
        id="sec-smart-contract"
        hidden={!sh("quote")}
      >
        {#key c.code}<SmartContractCard
            code={c.code}
            role="creator"
            brandName={c.brand.name}
            creatorName={studio.settings?.display_name ?? ""}
            deliverables={delivText(c.deliverables)}
            feeText={c.fee ? inr(c.fee) : c.type}
            defaultSigner={studio.settings?.display_name ?? ""}
          />{/key}
      </div>
      <section
        data-g="money"
        data-ic="doc"
        class="sec"
        id="sec-quote"
        hidden={!sh("quote")}
      >
        <h3 data-sum={sums.quote}>
          Quote &amp; agreement {#if quote}<span
              class="pill tint {QUOTE_STATUS[quote.status].k}"
            >
              {QUOTE_STATUS[quote.status].label}
            </span>{/if}
        </h3>
        {#if c.stage === "request" || c.stage === "negotiating"}
          <a class="of-entry" href="/studio/offer/{c.code}">
            <Icon name="shield" /><span>
              <b>Check the offer</b><small>
                What to push back on before you agree, from their agreement,
                brief and messages
              </small>
            </span><Icon name="chevR" />
          </a>
        {/if}
        {#if !quote}
          <p class="hint" style="margin:0 0 12px">
            No quote yet. Build one from your rate card; the brand accepts it
            online and it becomes the agreement.
          </p>
          <button
            class="btn sm primary"
            onclick={() => (quoteOpen = { editing: false })}
          >
            <Icon name="rupee" />Build quote
          </button>
        {:else}
          <div class="q-card">
            <div class="q-card-h">
              <b class="num">{money(quote.total, quote.currency)}</b><span
                class="hint"
              >
                Version {quote.version}{quote.sent_at
                  ? ` · sent ${fmt(quote.sent_at)}`
                  : ""}
              </span>
            </div>
            <div class="hint">
              {quote.items
                .map((i) => `${i.qty} ${plural(i.kind, i.qty)}`)
                .join(" · ")} · {usageLabel(quote.usage)}
            </div>
            <div class="hint">
              {payTerms(quote)} · {quote.revision_rounds} revision round{quote.revision_rounds ===
              1
                ? ""
                : "s"}{quote.exclusivity_days
                ? ` · ${quote.exclusivity_days} days exclusivity`
                : ""}
            </div>
            {#if quote.status === "changes" && quote.response_note}
              <blockquote class="note" style="margin:12px 0 0">
                <span>The brand asked</span>
                <p>{quote.response_note}</p>
              </blockquote>
            {/if}
            {#if quote.status === "accepted" && advanceDue}
              <div class="adv-card">
                <b>Ask for the {inr(advanceDue)} advance</b>
                <small>
                  Sends {c.brand.name} an advance invoice with your UPI QR and bank
                  details. When your bank's credit email matches it, or you mark
                  it paid, it counts as paid{quote.wait_advance
                    ? " and the shoot is on"
                    : ""}.
                </small>
                <button class="btn primary" onclick={() => (invoiceOpen = {})}>
                  Send the advance invoice
                </button>
              </div>
            {:else if quote.status === "accepted" && quote.wait_advance && advanceWaiting}
              <p class="hint adv-wait">
                <Icon name="clock" />The shoot waits until the advance arrives. {c
                  .brand.name} sees why.
              </p>
            {/if}
            {#if quote.status === "accepted"}
              <p class="hint" style="margin-top:8px">
                Accepted by {quote.accepted_name} ({quote.accepted_email}) on {quote.responded_at
                  ? fmtTime(quote.responded_at)
                  : ""}
              </p>
            {/if}
            <div class="q-actions">
              {#if quote.status === "draft"}
                <button
                  class="btn sm primary"
                  onclick={() => (quoteOpen = { base: quote, editing: true })}
                >
                  <Icon name="edit" />Edit and send
                </button>
              {:else if quote.status === "sent"}
                <button
                  class="btn sm"
                  onclick={() => (quoteOpen = { base: quote, editing: false })}
                >
                  <Icon name="edit" />New version
                </button>
                <a
                  class="btn sm ghost wa"
                  href={waShare(
                    c.contact_phone,
                    `Hi ${brandGreeting(c)}, I've sent the quote for ${c.code}: ${money(quote.total, quote.currency)}, ${payTerms(quote).toLowerCase()}. It's in your email${c.contact_email ? ` (${c.contact_email})` : ""}; you can accept it there in a minute, or here: ${location.origin}/brand/r/${c.code}`,
                  )}
                  target="_blank"
                  rel="noopener"
                >
                  <Icon name="send" />WhatsApp
                </a>
                <button
                  class="btn sm ghost"
                  onclick={async () =>
                    quote &&
                    (await ask({
                      title: `Withdraw quote v${quote.version}?`,
                      body: "The brand can no longer accept it. You can send a new version any time.",
                      ok: "Withdraw",
                      danger: true,
                    })) &&
                    withdrawQuote(quote)}
                >
                  Withdraw
                </button>
              {:else if quote.status === "changes" || quote.status === "withdrawn"}
                <button
                  class="btn sm primary"
                  onclick={() => (quoteOpen = { base: quote, editing: false })}
                >
                  <Icon name="edit" />Revise quote
                </button>
              {/if}
              {#if quote.status === "accepted" || quote.status === "sent"}
                <a
                  class="btn sm"
                  href="/agreement/{quote.id}"
                  target="_blank"
                  rel="noopener"
                >
                  <Icon name="eye" />{quote.status === "accepted"
                    ? "View agreement"
                    : "Preview"}
                </a>
              {/if}
            </div>
          </div>
          {#if c.quotes.length > 1}
            <button
              class="lnk hint"
              style="margin-top:10px"
              onclick={() => (showOld = !showOld)}
            >
              {showOld ? "Hide" : "Show"} earlier versions ({c.quotes.length -
                1})
            </button>
            {#if showOld}
              <ul class="old-list">
                {#each c.quotes.slice(1) as q (q.id)}
                  <li>
                    <span>Version {q.version}</span><b class="num">
                      {money(q.total, q.currency)}
                    </b><span class="pill tint {QUOTE_STATUS[q.status].k}">
                      {QUOTE_STATUS[q.status].label}
                    </span>
                  </li>
                {/each}
              </ul>
            {/if}
          {/if}
        {/if}
      </section>

      <section
        data-g="work"
        data-ic="pieces"
        class="sec"
        id="sec-deliv"
        hidden={!sh("deliv")}
      >
        <DeliverableTracker {c} cards={sheets} />
      </section>

      {#if c.stage === "wrapped" && studio.settings?.site_url}
        {@const s = studio.settings}
        <section
          data-g="brand"
          data-ic="repeat"
          class="sec rb-sec"
          id="sec-rebook"
          hidden={!sh("review")}
        >
          <h3>
            Book again<small class="sec-sub">
              {c.rebook_sent_at
                ? `sent ${fmt(c.rebook_sent_at.slice(0, 10))}`
                : c.contact_email && s.rebook_offer
                  ? "emailed a week after it wraps"
                  : "on WhatsApp"}
            </small>
          </h3>
          <p class="hint">
            Brands that liked working with you come back. Send {c.contact_name
              ? c.contact_name.split(" ")[0]
              : c.brand.name} a thank-you{s.rebook_offer && s.rebook_pct
              ? ` with ${s.rebook_pct}% off their next collab`
              : ""} and a link that books it again in a minute, with this collab's
            pieces filled in.
          </p>
          <blockquote class="rb-msg">{rebookText(c, s)}</blockquote>
          <a
            class="btn sm wa"
            href={rebookWhatsApp(c, s)}
            target="_blank"
            rel="noopener"
            onclick={rebookSent}
          >
            <Icon name="send" />{c.rebook_sent_at
              ? "Send again on WhatsApp"
              : "Send on WhatsApp"}
          </a>
        </section>
      {/if}
      {#if c.stage === "live" || c.stage === "wrapped"}<section
          data-g="brand"
          data-ic="star"
          class="sec"
          id="sec-rating"
          hidden={!sh("review")}
        >
          <h3>
            How was {c.brand.name}?<small class="sec-sub">anonymous</small>
          </h3>
          <BrandRating brand={c.brand} compact />
        </section>{/if}
      {#if c.stage === "live" || c.stage === "wrapped"}<section
          data-g="brand"
          data-ic="case"
          class="sec"
          id="sec-case"
          hidden={!sh("review")}
        >
          <h3>Case study<small class="sec-sub">for your page</small></h3>
          {#key c.id}<CaseStudy {c} />{/key}
        </section>{/if}
      {#if c.usage_ends}<section
          data-g="money"
          data-ic="shield"
          class="sec"
          id="sec-usage"
          hidden={!sh("usage")}
        >
          <h3>Usage rights</h3>
          <UsageRights {c} />
        </section>{/if}
      {#if rightsRows([c]).length}<section
          data-g="money"
          data-ic="shield"
          class="sec"
          id="sec-rights"
          hidden={!sh("rights")}
        >
          <h3>Ads and exclusivity</h3>
          <RightsCard {c} />
        </section>{/if}
      {#if ships(c)}<div
          data-g="work"
          data-ic="box"
          class="sec-wrap"
          id="sec-shipping"
          hidden={!sh("product")}
        >
          <ProductShipping {c} />
        </div>{/if}

      <section
        data-g="work"
        data-ic="cal"
        class="sec"
        id="sec-dates"
        hidden={!sh("dates")}
      >
        <h3 data-sum={sums.dates}>Dates</h3>
        <!-- Suggested only while a date is missing or the two clash (the draft after going live); dates she set stay hers. -->
        {#if dates && c.stage !== "live" && c.stage !== "wrapped" && c.stage !== "declined" && (!c.draft_date || !c.live_date || c.live_date < c.draft_date) && (c.draft_date !== dates.draft || c.live_date !== dates.live)}
          <div class="date-sug">
            <Icon name="spark" />
            <span>
              <em class="ds-eb">Suggested dates</em>Draft {fmtY(dates.draft)}, {noPost(
                c,
              )
                ? "deliver"
                : "live"}
              {fmtY(dates.live)}{#if dates.why}<small>{dates.why}</small>{/if}
            </span>
            <button
              class="btn sm"
              onclick={() =>
                c &&
                dates &&
                updateCollab(c.id, {
                  draft_date: dates.draft,
                  live_date: dates.live,
                })}
            >
              Use
            </button>
          </div>
        {/if}
        {#if sheets}
          <!-- Phone sheet: each date a row with a small calendar leaf; tap the row to change it. -->
          <div class="dl">
            {#if ships(c) || c.product_date}{@render drow(
                "d-product",
                "Product arrives",
                c.product_date,
                "#FFAE6B",
                c.product_received_at ? "Received ✓" : "",
                "",
                (v) => save("product_date", v || null),
              )}{/if}
            {#if ["confirmed", "creating"].includes(c.stage) || c.shoot_date}
              {@render drow(
                "d-shoot",
                "Shoot day",
                c.shoot_date,
                "#9C7BFF",
                c.shot_at ? "Shot ✓" : "",
                c.shot_at ? "done, editing" : "",
                (v) => save("shoot_date", v || null),
              )}
              {#if c.shot_at && (c.stage === "confirmed" || c.stage === "creating")}<div
                  class="dl-act"
                >
                  <span>
                    Shoot marked done {fmt(c.shot_at.slice(0, 10))}
                  </span><button
                    class="lnk"
                    onclick={() => c && updateCollab(c.id, { shot_at: null })}
                  >
                    Undo
                  </button>
                </div>
              {:else if !c.shot_at && c.shoot_date && diff(c.shoot_date) <= 0 && (c.stage === "confirmed" || c.stage === "creating")}<div
                  class="dl-act"
                >
                  <span>Did the shoot happen?</span><button
                    class="btn sm primary"
                    onclick={shotDone}
                  >
                    <Icon name="check" />Shoot done
                  </button>
                </div>{/if}
            {/if}
            {@render drow(
              "d-draft",
              "Draft to the brand",
              c.draft_date,
              "#C9B6FF",
              lastDraft?.status === "approved" ? "Approved" : "",
              "",
              (v) => save("draft_date", v || null),
            )}
            {@render drow(
              "d-live",
              noPost(c) ? "Delivery date" : "Goes live",
              c.live_date,
              "#F25A90",
              c.stage === "live" || c.stage === "wrapped"
                ? noPost(c)
                  ? "Delivered"
                  : "Live"
                : "",
              c.live_time ? timeLabel(c.live_time.slice(0, 5)) : "",
              (v) => save("live_date", v || null),
            )}
            {#if c.live_date && !["live", "wrapped", "declined"].includes(c.stage)}
              <div class="dl-r">
                <span
                  class="dl-leaf time"
                  style="--h:#7FDDB0"
                  aria-hidden="true"
                >
                  <em>Time</em><b><Icon name="clock" /></b>
                </span>
                <span class="dl-t">
                  <b>Post at</b><small>
                    {c.live_time
                      ? timeLabel(c.live_time.slice(0, 5))
                      : "Pick a time"} · we remind you 30 min before
                  </small>
                </span>
                <Icon name="chevR" />
                <Select
                  id="d-time"
                  class="dl-pick"
                  ariaLabel="Post at"
                  value={c.live_time?.slice(0, 5) ?? undefined}
                  placeholder="Pick a time"
                  options={timeOptions(c.live_time)}
                  onchange={(v) => save("live_time", v)}
                />
              </div>
            {/if}
          </div>
        {:else}
          <div class="fields">
            {#if ships(c) || c.product_date}
              <div class="f">
                <label for="d-product">Product arrives</label><DatePicker
                  id="d-product"
                  value={c.product_date}
                  onchange={(v) => save("product_date", v || null)}
                />
              </div>
            {/if}
            {#if ["confirmed", "creating"].includes(c.stage) || c.shoot_date}
              <div class="f">
                <label for="d-shoot">Shoot day</label><DatePicker
                  id="d-shoot"
                  value={c.shoot_date}
                  onchange={(v) => save("shoot_date", v || null)}
                />
                {#if c.shot_at}<span class="shot-done">
                    <Icon name="check" />Shoot done {fmt(
                      c.shot_at.slice(0, 10),
                    )} · editing{#if c.stage === "confirmed" || c.stage === "creating"}<button
                        class="lnk"
                        onclick={() =>
                          c && updateCollab(c.id, { shot_at: null })}
                      >
                        Undo
                      </button>{/if}
                  </span>
                {:else if c.shoot_date && diff(c.shoot_date) <= 0 && (c.stage === "confirmed" || c.stage === "creating")}<button
                    class="btn sm shot-btn"
                    onclick={shotDone}
                  >
                    <Icon name="check" />Shoot done
                  </button>{/if}
              </div>
            {/if}
            <div class="f">
              <label for="d-draft">Draft due to brand</label><DatePicker
                id="d-draft"
                value={c.draft_date}
                onchange={(v) => save("draft_date", v || null)}
              />
            </div>
            <div class="f">
              <label for="d-live">
                {noPost(c) ? "Delivery date" : "Go-live date"}
              </label><DatePicker
                id="d-live"
                value={c.live_date}
                onchange={(v) => save("live_date", v || null)}
              />
            </div>
            {#if c.live_date && !["live", "wrapped", "declined"].includes(c.stage)}
              <div class="f">
                <label for="d-time">
                  Post at <span class="hint">(alert 30 min before)</span>
                </label><Select
                  id="d-time"
                  value={c.live_time?.slice(0, 5) ?? undefined}
                  placeholder="Pick a time"
                  options={timeOptions(c.live_time)}
                  onchange={(v) => save("live_time", v)}
                />
              </div>
            {/if}
          </div>
        {/if}
        {#if best && !noPost(c) && c.live_date && !["live", "wrapped", "declined"].includes(c.stage) && c.live_time?.slice(0, 5) !== best.value}
          <div class="date-sug">
            <Icon name="spark" />
            <span>
              <em class="ds-eb">Your best time</em>{slotLabel(best)}<small>
                {postingEvidence(best)}
              </small>
            </span>
            <button
              class="btn sm"
              onclick={() => best && save("live_time", best.value)}
            >
              Use {timeLabel(best.value)}
            </button>
          </div>
        {/if}
      </section>

      <section
        data-g="work"
        data-ic="pin"
        class="sec"
        id="sec-travel"
        hidden={!sh("travel")}
      >
        <h3 data-sum={sums.travel}>Shoot location &amp; travel</h3>
        <CollabTravel {c} />
      </section>

      <section
        data-g="work"
        data-ic="film"
        class="sec"
        id="sec-drafts"
        hidden={!sh("drafts")}
      >
        <h3 data-sum={sums.drafts}>
          Drafts for approval
          {#if roundsIncluded !== null}<span>
              {Math.max(0, c.drafts.length - 1)} of {roundsIncluded} revision{roundsIncluded ===
              1
                ? ""
                : "s"} used
            </span>{/if}
        </h3>
        {#each c.drafts as d (d.id)}
          <div class="draft-row">
            <div class="draft-h">
              <b>Round {d.round}</b>
              {#if viaLabel(d.sent_via)}<span class="df-via-pill">
                  {viaLabel(d.sent_via)}
                </span>{/if}
              <span class="pill tint {DRAFT_STATUS[d.status].k}">
                {DRAFT_STATUS[d.status].label}
              </span>
              <span class="hint">{fmt(d.submitted_at)}</span>
            </div>
            {#if d.file_path}<DraftPlayer
                path={d.file_path}
                type={d.file_type}
                comments={(d.comments ?? [])
                  .map((x) => ({
                    id: x.id,
                    at: x.at_seconds === null ? null : Number(x.at_seconds),
                    body: x.body,
                    name: x.name,
                  }))
                  .sort((a, b) => (a.at ?? 1e9) - (b.at ?? 1e9))}
              />{/if}
            {#if d.preview_path}<p class="hint draft-wm">
                <Icon name="shield" />{d.released_at
                  ? "The brand can open the clean file."
                  : "The brand sees a watermarked preview until this collab is paid."}{#if !d.released_at}<button
                    type="button"
                    class="lnk"
                    onclick={() => releaseDraft(d.id, c.id)}
                  >
                    Send the clean file now
                  </button>{/if}
              </p>{/if}
            {#if d.link}<a
                class="lnk draft-link"
                href={d.link}
                target="_blank"
                rel="noopener"
              >
                {d.link}
              </a>{/if}
            {#if d.caption}<p class="draft-cap">{d.caption}</p>{/if}
            {#if d.feedback}<blockquote class="note" style="margin:8px 0 0">
                <span>
                  {d.status === "approved" ? "Brand note" : "Changes asked"} · {d.responded_by}
                </span>
                <p>{d.feedback}</p>
              </blockquote>{/if}
            {#if d.note && !d.file_path && !d.link}<p
                class="hint"
                style="margin:6px 0 0"
              >
                {d.note}
              </p>{/if}
            {#if d.status === "pending"}
              <div class="df-dec">
                <small>
                  Brand replied on {viaLabel(d.sent_via) || "WhatsApp / IG"}?
                </small>
                <div class="df-dec-acts">
                  <button
                    type="button"
                    class="df-dec-ok"
                    disabled={decisionBusy}
                    onclick={async () => {
                      decisionBusy = true;
                      await recordDraftDecision(d, c.id, "approved");
                      decisionBusy = false;
                    }}
                  >
                    <Icon name="check" />Mark approved
                  </button>
                  <button
                    type="button"
                    class="df-dec-chg"
                    disabled={decisionBusy}
                    onclick={() => {
                      changeDraftId = changeDraftId === d.id ? null : d.id;
                      changeNote = "";
                    }}
                  >
                    <Icon name="edit" />Changes asked
                  </button>
                </div>
                {#if changeDraftId === d.id}
                  <div class="df-dec-form">
                    <input
                      class="inp"
                      placeholder="What changes did they ask for? (optional)"
                      bind:value={changeNote}
                    />
                    <button
                      type="button"
                      class="btn sm"
                      disabled={decisionBusy}
                      onclick={async () => {
                        decisionBusy = true;
                        const ok = await recordDraftDecision(
                          d,
                          c.id,
                          "changes",
                          changeNote,
                        );
                        decisionBusy = false;
                        if (ok) {
                          changeDraftId = null;
                          changeNote = "";
                        }
                      }}
                    >
                      Save
                    </button>
                  </div>
                {/if}
              </div>
            {/if}
            <SchedulePost {c} {d} />
          </div>
        {/each}
        {#if !lastDraft || lastDraft.status !== "pending"}
          {#if roundsIncluded !== null && c.drafts.length > roundsIncluded}
            <p class="hint warn-text">
              This would be an extra round beyond the {roundsIncluded} included in
              the agreement.
            </p>
          {/if}
          <form class="draft-form" onsubmit={sendDraft}>
            <div class="df-h">
              <span>New draft</span><b>Round {c.drafts.length + 1}</b>
            </div>
            <div
              class="df-via"
              role="tablist"
              aria-label="How are you sharing this draft?"
            >
              <button
                type="button"
                role="tab"
                aria-selected={draftForm.sent_via === "miracle"}
                class:on={draftForm.sent_via === "miracle"}
                onclick={() => (draftForm.sent_via = "miracle")}
              >
                Upload / link
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={draftForm.sent_via === "whatsapp"}
                class:on={draftForm.sent_via === "whatsapp"}
                onclick={() => (draftForm.sent_via = "whatsapp")}
              >
                WhatsApp
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={draftForm.sent_via === "instagram"}
                class:on={draftForm.sent_via === "instagram"}
                onclick={() => (draftForm.sent_via = "instagram")}
              >
                Instagram DM
              </button>
            </div>
            {#if draftForm.sent_via === "miracle"}
              <div class="df-file">
                <input
                  id="dr-file"
                  type="file"
                  accept="video/mp4,video/quicktime,video/webm,image/jpeg,image/png,image/webp,image/heic"
                  onchange={(e) =>
                    (draftFile =
                      (e.currentTarget as HTMLInputElement).files?.[0] ?? null)}
                />
                <label for="dr-file" class="df-drop" class:has={!!draftFile}>
                  <span class="df-ic">
                    <Icon name={draftFile ? "check" : "plus"} />
                  </span>
                  <b>{draftFile ? draftFile.name : "Upload the draft"}</b>
                  <small>
                    {draftFile
                      ? `${Math.max(1, Math.round(draftFile.size / 1048576))} MB · tap to change`
                      : `Video or photo, up to ${DRAFT_MAX_MB} MB`}
                  </small>
                </label>
                {#if draftFile && draftFile.size > DRAFT_MAX_MB * 1024 * 1024}<p
                    class="hint warn-text"
                    style="margin-top:6px"
                  >
                    {Math.round(draftFile.size / 1048576)} MB is too big. Add a Drive
                    link below instead.
                  </p>{/if}
              </div>
              <div class="f">
                <label for="dr-link">Or a link to it</label><input
                  class="inp"
                  id="dr-link"
                  placeholder="Google Drive or WeTransfer link"
                  bind:value={draftForm.link}
                />
              </div>
            {:else}
              <div class="df-off">
                <Icon
                  name={draftForm.sent_via === "whatsapp" ? "send" : "insta"}
                />
                <div>
                  <b>
                    Track draft sent on {draftForm.sent_via === "whatsapp"
                      ? "WhatsApp"
                      : "Instagram DM"}
                  </b>
                  <small>
                    No file upload needed. Logging this moves the collab to
                    "With the brand" and lets you mark it approved once they
                    reply.
                  </small>
                </div>
              </div>
            {/if}
            <div class="f">
              <label for="dr-cap">Caption</label>
              <div class="df-starts">
                <span>Start from the brief</span><button
                  type="button"
                  onclick={() =>
                    c && (draftForm.caption = captionStarter(c, "short"))}
                >
                  Short
                </button><button
                  type="button"
                  onclick={() =>
                    c && (draftForm.caption = captionStarter(c, "detailed"))}
                >
                  Detailed
                </button><button
                  type="button"
                  class="ai"
                  disabled={capBusy}
                  onclick={writeCaption}
                >
                  <Icon name="spark" />{capBusy ? "Writing…" : "Write with AI"}
                </button>
              </div>
              <textarea
                class="inp"
                id="dr-cap"
                rows="3"
                placeholder="#ad The caption you plan to post, with @brand tag"
                bind:value={draftForm.caption}></textarea>{#if shots.length}<div
                  class="ai-shots"
                >
                  <span class="lbl-t">Shot list</span>
                  <ol>
                    {#each shots as sh, i (i)}<li>{sh}</li>{/each}
                  </ol>
                </div>{/if}
              {#if draftForm.caption.trim()}
                {@const bc = briefCheck(
                  draftForm.caption,
                  c.brand.instagram,
                  c.brief_details,
                  c.type,
                )}
                <div class="cap-check" aria-live="polite">
                  {#each bc.items as it (it.label)}<span class:ok={it.ok}>
                      <Icon name={it.ok ? "check" : "x"} />{it.label}
                    </span>{/each}
                </div>
                <DraftPrecheck
                  {c}
                  caption={draftForm.caption}
                  file={draftFile}
                />
              {/if}
            </div>
            <div class="f">
              <label for="dr-note">
                Note for the brand <span class="hint">(optional)</span>
              </label><input
                class="inp"
                id="dr-note"
                bind:value={draftForm.note}
              />
            </div>
            {#if draftProg}
              <div class="draft-prog" role="status">
                <div class="draft-prog-t">
                  <span>{draftProg.label}</span><button
                    type="button"
                    class="lnk"
                    onclick={() => draftStop?.abort()}
                  >
                    Cancel
                  </button>
                </div>
                <div class="draft-bar">
                  <i style="width:{draftProg.pct}%"></i>
                </div>
                <small>
                  Keep this screen open. If the signal drops, the upload carries
                  on from where it stopped.
                </small>
              </div>
            {:else}
              <button
                class="btn df-send"
                type="submit"
                disabled={draftBusy ||
                  (draftForm.sent_via === "miracle" &&
                    !draftFile &&
                    !draftForm.link.trim() &&
                    !draftForm.caption.trim())}
              >
                <Icon
                  name={draftForm.sent_via === "instagram" ? "insta" : "send"}
                />
                {draftForm.sent_via === "whatsapp"
                  ? `Log round ${c.drafts.length + 1} sent on WhatsApp`
                  : draftForm.sent_via === "instagram"
                    ? `Log round ${c.drafts.length + 1} sent on Instagram DM`
                    : `Send draft ${c.drafts.length + 1} for approval`}
              </button>
            {/if}
          </form>
        {:else}
          <p class="hint">
            Waiting for the brand to review round {lastDraft.round}.
          </p>
        {/if}
      </section>

      {#if ["confirmed", "creating", "live", "wrapped"].includes(c.stage) && !noPost(c)}
        <section
          data-g="work"
          data-ic="check"
          class="sec"
          id="sec-check"
          hidden={!sh("check")}
        >
          <h3 data-sum={sums.check}>
            Posting checklist <span>
              {CHECKLIST.length - checklistMissing(c).length} of {CHECKLIST.length}
            </span>
          </h3>
          <div class="ck-bar" aria-hidden="true">
            {#each CHECKLIST as item, i (item.key)}<i
                class:on={i < CHECKLIST.length - checklistMissing(c).length}
              ></i>{/each}
          </div>
          {#each CHECKLIST as item (item.key)}
            <label
              class="check-row ck-row"
              class:done={!!c.checklist?.[item.key]}
            >
              <input
                type="checkbox"
                class="cbx"
                checked={!!c.checklist?.[item.key]}
                onchange={(e) =>
                  c &&
                  setChecklist(c, {
                    [item.key]: (e.currentTarget as HTMLInputElement).checked,
                  })}
              />
              <span>{item.label}</span>
              {#if capCheck && item.key === "ad_tag"}<small
                  class:ok={capCheck.ad_tag}
                >
                  {capCheck.ad_tag ? "found in caption" : "not in caption"}
                </small>{/if}
              {#if capCheck && item.key === "brand_tag"}<small
                  class:ok={capCheck.brand_tag}
                >
                  {capCheck.brand_tag
                    ? `@${c.brand.instagram} found`
                    : `@${c.brand.instagram || "brand"} missing`}
                </small>{/if}
            </label>
          {/each}
          <p class="hint ck-note">
            <Icon name="shield" />Indian advertising rules (ASCI) need paid
            posts and gifted products to be clearly marked.
          </p>
        </section>
      {/if}

      <div
        data-g="work"
        data-ic="ig"
        class="sec-wrap"
        id="sec-posts"
        hidden={!sh("posts")}
      >
        <CollabPosts {c} />
      </div>
      {#if c.type !== "barter" || c.links?.length}<div
          data-g="work"
          data-ic="tag"
          class="sec-wrap"
          id="sec-promo"
          hidden={!sh("link")}
        >
          <CollabLink {c} />
        </div>{/if}

      {#if isPaid(c)}
        <section
          data-g="money"
          data-ic="wallet"
          class="sec"
          id="sec-pay"
          hidden={!sh("pay")}
        >
          <h3 data-sum={sums.pay}>
            Payment {#if issuedInvoices.length}<span>
                {issuedInvoices.length} invoice{issuedInvoices.length === 1
                  ? ""
                  : "s"}
              </span>{/if}
          </h3>
          {#if sheets}
            <!-- Phone sheet: what's owed as one ticket, the one thing to do next, and how it goes from there. -->
            {@const paid = c.pay_status === "paid"}
            {@const sent = c.invoices.some(
              (i) => i.status === "sent" || i.status === "partly_paid",
            )}
            <div class="py-tk">
              <div class="py-top">
                <span>
                  <em>{paid ? "Paid" : "Yet to come"}</em><b>
                    {inr(
                      paid
                        ? issuedInvoices.length
                          ? c.fee
                          : c.pay_received
                        : balance,
                    )}
                  </b>
                </span>
                <span
                  class="py-pill {paid
                    ? 'ok'
                    : overdue(c)
                      ? 'bad'
                      : sent
                        ? 'info'
                        : 'warn'}"
                >
                  {paid
                    ? "Paid"
                    : overdue(c)
                      ? "Overdue"
                      : sent
                        ? "Invoice sent"
                        : "Not invoiced"}
                </span>
              </div>
              <i aria-hidden="true"></i>
              <div class="py-foot">
                <span>Fee agreed {inr(c.fee)}</span><span>
                  {paid && c.paid_on
                    ? `Paid ${fmt(c.paid_on)}`
                    : c.pay_due
                      ? `Due ${fmt(c.pay_due)}`
                      : (c.stage === "live" || c.stage === "wrapped") &&
                          c.live_date
                        ? `Live since ${fmt(c.live_date)}`
                        : "Paid after it goes live"}
                </span>
              </div>
            </div>
            {#if !issuedInvoices.length && !paid}
              <button class="py-cta" onclick={() => (invoiceOpen = {})}>
                <Icon name="doc" /><span>
                  <b>Create invoice</b><small>
                    Filled in from the agreed quote
                  </small>
                </span><Icon name="chevR" />
              </button>
              <div class="py-how">
                <span>How it goes</span>
                <div class="py-stubs">
                  <div class="now">
                    <em>Now</em><span class="py-sic">
                      <Icon name="doc" />
                    </span><b>Make</b><small>Number, GST and bank added</small>
                  </div>
                  <div>
                    <em>Then</em><span class="py-sic">
                      <Icon name="send" />
                    </span><b>Send</b><small>On WhatsApp or email</small>
                  </div>
                  <div>
                    <em>Last</em><span class="py-sic">
                      <Icon name="check" />
                    </span><b>Get paid</b><small>
                      UPI or bank, straight to you
                    </small>
                  </div>
                </div>
              </div>
            {/if}
          {/if}
          {#each c.invoices as inv (inv.id)}
            <div class="inv-row" class:muted={inv.status === "cancelled"}>
              <div class="inv-row-h">
                <b>{inv.number ?? "Draft invoice"}</b>
                <span class="pill tint {INVOICE_STATUS[inv.status].k}">
                  {INVOICE_STATUS[inv.status].label}
                </span>
                <span class="hint">{KIND_LABEL[inv.kind]}</span>
                <b class="num" style="margin-left:auto">
                  {money(inv.total, inv.currency)}
                </b>
              </div>
              <div class="hint">
                {#if inv.status === "paid"}Paid {fmt(
                    inv.paid_on,
                  )}{inv.tds_deducted
                    ? ` · TDS ${inr(inv.tds_deducted)}`
                    : ""}{inv.payment_ref ? ` · Ref ${inv.payment_ref}` : ""}
                {:else if inv.status !== "draft" && inv.status !== "cancelled"}Due
                  {fmt(inv.due_date)} · {inr(balanceDue(inv))} to receive{inv
                    .reminders_sent.length
                    ? ` · ${inv.reminders_sent.length} reminder${inv.reminders_sent.length > 1 ? "s" : ""} sent`
                    : ""}
                {:else if inv.status === "draft"}Not sent yet{/if}
              </div>
              {#if inv.claim_at && (inv.status === "sent" || inv.status === "partly_paid")}
                <div class="claim-box">
                  <Icon name="wallet" />
                  <span>
                    <b>
                      {c.brand.name} says they paid {inr(
                        Number(inv.claim_amount),
                      )}
                    </b>
                    on {fmt(inv.claim_on)} · ref {inv.claim_ref}. Check your
                    bank.
                  </span>
                  <button
                    class="btn sm primary"
                    onclick={() =>
                      recordPayment(inv, {
                        amount: Number(inv.claim_amount) || 0,
                        tds: inv.tds_amount,
                        date: inv.claim_on ?? todayIso(),
                        ref: inv.claim_ref ?? "",
                      })}
                  >
                    <Icon name="check" />It arrived
                  </button>
                  <button
                    class="btn sm ghost"
                    onclick={async () => {
                      if (
                        await ask({
                          title: "Not received yet?",
                          body: "The brand sees that the payment hasn’t arrived yet, and reminders start again.",
                          ok: "Not received",
                        })
                      ) {
                        await supabase.rpc("invoice_claim_reject", {
                          p_invoice: inv.id,
                        });
                        reloadCollabs();
                      }
                    }}
                  >
                    Not received
                  </button>
                </div>
              {/if}
              <div class="q-actions">
                {#if inv.status === "draft"}
                  <button
                    class="btn sm primary"
                    onclick={() => (invoiceOpen = { editing: inv })}
                  >
                    <Icon name="edit" />Edit and send
                  </button>
                  <button
                    class="btn sm ghost"
                    onclick={async () =>
                      (await ask({
                        title: "Delete this draft invoice?",
                        ok: "Delete",
                        danger: true,
                      })) && cancelInvoice(inv)}
                  >
                    Delete
                  </button>
                {:else}
                  <a
                    class="btn sm"
                    href="/invoice/{inv.public_token}"
                    target="_blank"
                    rel="noopener"
                  >
                    <Icon name="eye" />View / PDF
                  </a>
                  <button
                    class="btn sm ghost"
                    onclick={() =>
                      copyText(
                        `${location.origin}/invoice/${inv.public_token}`,
                        "Invoice link copied",
                      )}
                  >
                    <Icon name="copy" />Link
                  </button>
                  {#if inv.status === "sent" || inv.status === "partly_paid"}
                    {@const late = !!inv.due_date && inv.due_date < todayIso()}
                    <a
                      class="btn sm ghost wa"
                      href={waShare(
                        c.contact_phone,
                        `Hi ${brandGreeting(c)}! \uD83D\uDE0A\n\nHope you are doing great!\n\n${
                          late
                            ? `Just a gentle reminder for invoice (${inv.number}) of ${inr(balanceDue(inv))}, which was due on ${fmt(inv.due_date)}.`
                            : `Sharing the invoice (${inv.number}) for ${inr(balanceDue(inv))}.`
                        } You can conveniently make the payment via UPI or bank transfer using the link below:\n\n${location.origin}/invoice/${inv.public_token}\n\nThank you for your support and trust. It was a pleasure working with you/team, and I look forward to many more collaborations! \uD83D\uDE0A\uD83D\uDE4C\uD83C\uDFFB\u2728`,
                      )}
                      target="_blank"
                      rel="noopener"
                    >
                      <Icon name="send" />WhatsApp
                    </a>
                  {/if}
                  {#if inv.status === "sent" || inv.status === "partly_paid"}
                    <button
                      class="btn sm primary"
                      onclick={() => (paymentOpen = inv)}
                    >
                      <Icon name="wallet" />Record payment
                    </button>
                    {#if inv.due_date && inv.due_date < todayIso()}<a
                        class="btn sm"
                        href="/studio/payments/late/{inv.id}"
                      >
                        <Icon name="alert" />Late: next steps
                      </a>{/if}
                    <button
                      class="btn sm ghost danger"
                      onclick={async () =>
                        (await ask({
                          title: `Cancel invoice ${inv.number}?`,
                          body: "It is marked cancelled (the number is kept for your records) and payment reminders stop.",
                          ok: "Cancel invoice",
                          cancel: "Keep it",
                          danger: true,
                        })) && cancelInvoice(inv)}
                    >
                      Cancel
                    </button>
                  {/if}
                  {#if inv.status === "paid" && inv.tds_deducted > 0}
                    <label class="check-row" style="padding:0">
                      <input
                        type="checkbox"
                        class="cbx"
                        checked={inv.tds_certificate}
                        onchange={(e) =>
                          setInvoiceFlags(inv, {
                            tds_certificate: (
                              e.currentTarget as HTMLInputElement
                            ).checked,
                          })}
                      /><span>TDS certificate (Form 16A) received</span>
                    </label>
                  {/if}
                {/if}
              </div>
            </div>
          {/each}
          {#if !sheets || issuedInvoices.length}<button
              class="btn sm {issuedInvoices.length ? '' : 'primary'}"
              style="margin-bottom:14px"
              onclick={() => (invoiceOpen = {})}
            >
              <Icon name="plus" />{sheets
                ? "Another invoice"
                : "Create invoice"}
            </button>{/if}
          {#if sheets && c.pay_status !== "paid"}
            <div class="py-rows">
              <button onclick={() => c && markPaid(c)}>
                <b>Already paid?</b><small>Mark paid in full</small><Icon
                  name="chevR"
                />
              </button>
              {#if !issuedInvoices.length}<button
                  onclick={() => (byHand = !byHand)}
                  aria-expanded={byHand}
                >
                  <b>Invoiced outside the app?</b><small>
                    {byHand ? "Hide" : "Track it by hand"}
                  </small><Icon name={byHand ? "chevU" : "chevD"} />
                </button>{/if}
            </div>
          {/if}
          {#if !issuedInvoices.length}
            {#if !sheets || !(c.stage === "live" || c.stage === "wrapped")}<p
                class="hint"
                style="margin:0 0 10px"
              >
                {c.stage === "live" || c.stage === "wrapped"
                  ? "Not invoiced yet. Tap Create invoice: it fills in from the agreed quote."
                  : studio.settings?.autopilot_invoice && c.type !== "barter"
                    ? c.contact_email
                      ? "Auto-pilot sends the invoice when the post goes live (and any advance when the quote is accepted)."
                      : "Add the brand email under Brand contact and auto-pilot sends the invoice when the post goes live."
                    : "No invoice from the app yet."}
              </p>{/if}
            <details
              class="by-hand"
              class:py-hand={sheets}
              open={editPay ||
                (sheets && byHand) ||
                c.pay_status === "paid" ||
                undefined}
            >
              <summary>
                {c.pay_status === "paid"
                  ? "Payment details"
                  : "Track a payment by hand instead"}
              </summary>
              <div class="fields">
                <div class="f">
                  <label for="p-st">Status</label>
                  <Select
                    id="p-st"
                    value={c.pay_status as string}
                    options={(
                      ["pending", "advance", "invoiced", "paid"] as const
                    ).map((s) => ({ value: s as string, label: PAY_LABEL[s] }))}
                    onchange={(v) =>
                      v === "paid" && c ? markPaid(c) : save("pay_status", v)}
                  />
                </div>
                <div class="f">
                  <label for="p-rec">Received so far</label>
                  <div class="pre">
                    <span>₹</span><input
                      class="inp num"
                      type="number"
                      inputmode="numeric"
                      min="0"
                      id="p-rec"
                      value={c.pay_received || ""}
                      onchange={(e) => save("pay_received", num(e))}
                    />
                  </div>
                </div>
                {#if c.pay_status === "paid"}<div class="f">
                    <label for="p-on">Paid on</label><DatePicker
                      id="p-on"
                      value={c.paid_on}
                      onchange={(v) => save("paid_on", v || null)}
                    />
                  </div>{/if}
                <div class="f">
                  <label for="p-inv">Invoice no.</label><input
                    class="inp"
                    id="p-inv"
                    value={c.invoice_no}
                    placeholder="INV-1048"
                    onchange={(e) => save("invoice_no", val(e))}
                  />
                </div>
                <div class="f">
                  <label for="p-due">Payment due</label><DatePicker
                    id="p-due"
                    value={c.pay_due}
                    onchange={(v) => save("pay_due", v || null)}
                  />
                </div>
              </div>
            </details>
          {/if}
          {#if payMismatch && c}
            <div class="pay-fix">
              <Icon name="alert" />
              <span>
                <b>
                  Received {inr(c.pay_received)}, but the fee is {inr(c.fee)}.
                </b><small>
                  If one of them is a typo, fix it here. Earnings and reports
                  use the amount received.
                </small>
              </span>
              <button
                class="btn sm"
                onclick={() => c && save("pay_received", Number(c.fee) || 0)}
              >
                Received was {inr(c.fee)}
              </button>
              <button
                class="btn sm ghost"
                onclick={() => c && save("fee", Number(c.pay_received) || 0)}
              >
                Fee was {inr(c.pay_received)}
              </button>
            </div>
          {/if}
          <div class="balance" hidden={sheets}>
            {#if c.pay_status === "paid"}
              <span class="pill tint k-pay"><Icon name="check" />Paid</span><b>
                {inr(issuedInvoices.length ? c.fee : c.pay_received)}
              </b><span class="hint">on {fmt(c.paid_on)}</span>
              {#if !issuedInvoices.length}<button
                  class="btn sm ghost"
                  onclick={() => {
                    editPay = true;
                    document.getElementById("p-rec")?.focus();
                  }}
                >
                  <Icon name="edit" />Edit
                </button>{/if}
            {:else}
              <span title="Your fee not yet received (before GST and TDS)">
                Fee yet to come
              </span><b>{inr(balance)}</b>
              {#if overdue(c)}<span class="pill tint k-bad">Overdue</span>{/if}
              <button class="btn sm" onclick={() => c && markPaid(c)}>
                Mark paid in full
              </button>
            {/if}
          </div>
        </section>
      {/if}

      {#if ["confirmed", "creating", "live", "wrapped"].includes(c.stage) || c.files?.length}<div
          data-g="more"
          data-ic="folder"
          class="sec-wrap"
          id="sec-files"
          hidden={!sh("files")}
        >
          <CollabFiles {c} />
        </div>{/if}
      {#if ["confirmed", "creating", "live", "wrapped"].includes(c.stage) || c.expenses?.length}<div
          data-g="money"
          data-ic="receipt"
          class="sec-wrap"
          id="sec-costs"
          hidden={!sh("costs")}
        >
          <CollabCosts {c} />
        </div>{/if}

      <section
        data-g="more"
        data-ic="bell"
        class="sec"
        id="sec-follow"
        hidden={!sh("follow")}
      >
        <h3>Follow-up reminder</h3>
        <div class="fields">
          <div class="f">
            <label for="fu-d">Remind me on</label><DatePicker
              id="fu-d"
              value={c.follow_date}
              onchange={(v) => save("follow_date", v || null)}
            />
          </div>
          <div class="f">
            <label for="fu-n">About</label><input
              class="inp"
              id="fu-n"
              value={c.follow_note}
              placeholder="Ask for product tracking"
              onchange={(e) => save("follow_note", val(e))}
            />
          </div>
        </div>
        {#if c.follow_date}<button
            class="btn sm follow-done"
            onclick={() => c && completeFollow(c)}
          >
            <Icon name="check" />Mark follow-up done
          </button>{/if}
      </section>

      <section
        data-g="brand"
        data-ic="link"
        class="sec"
        id="sec-brand"
        hidden={!sh("brand")}
      >
        <h3>
          Brand access {#if c.track_sent_at}<span>
              link sent {fmt(c.track_sent_at.slice(0, 10))}
            </span>{/if}
        </h3>
        <div class="ba2-stack">
          <!-- Private Tracking Link Hero Card -->
          <div class="ba2-card hero">
            <div class="ba2-top">
              <span class="ba2-eb">Private tracking link</span>
              <span class="ba2-pill" class:ok={!!c.track_sent_at}>
                {c.track_sent_at
                  ? `Sent ${fmt(c.track_sent_at.slice(0, 10))}`
                  : "Zero-login · Live"}
              </span>
            </div>
            <p class="ba2-desc">
              The brand sees live status, dates, drafts and what’s next without
              signing up.
            </p>
            <div class="ba2-url">
              <Icon name="link" />
              <span>{trackUrl(c).replace(/^https?:\/\//, "")}</span>
              <a
                href={trackUrl(c)}
                target="_blank"
                rel="noopener"
                aria-label="Preview brand tracking page"
              >
                <Icon name="eye" /><span>Preview</span>
              </a>
            </div>
            <div class="ba2-acts">
              <button
                type="button"
                class="ba2-neo"
                onclick={() =>
                  c &&
                  copyText(
                    statusMessage(c),
                    "Message with the link copied. Paste it in their DM",
                  )}
              >
                <Icon name="copy" /><span>Copy for DM</span>
              </button>
              <button
                type="button"
                class="ba2-btn"
                onclick={() => c && copyText(trackUrl(c), "Link copied")}
              >
                <Icon name="link" /><span>Link only</span>
              </button>
              {#if c.contact_email}
                <button
                  type="button"
                  class="ba2-btn pri"
                  disabled={trackBusy}
                  onclick={() => c && emailTrack(c)}
                >
                  {#if trackBusy}<span class="spinner"></span>{:else}<Icon
                      name="send"
                    />{/if}
                  <span>{c.track_sent_at ? "Email again" : "Email it"}</span>
                </button>
              {/if}
            </div>
            {#if !c.contact_email}
              <small class="ba2-subhint">
                Add the brand’s email under Brand contact to send this link by
                email.
              </small>
            {/if}
          </div>

          <!-- Live Status Update Card -->
          <div class="ba2-card">
            <div class="ba2-top">
              <label class="ba2-eb" for="f-note">Live update for brand</label>
              <small class="ba2-meta">Shown on tracking page</small>
            </div>
            <div class="ba2-chips">
              {#each ["Shoot wrapped", "Editing draft now", "Draft coming soon", "Ready to post"] as quick (quick)}
                <button
                  type="button"
                  class="ba2-chip"
                  class:on={c.note_for_brand === quick}
                  onclick={() => save("note_for_brand", quick)}
                >
                  {quick}
                </button>
              {/each}
            </div>
            <textarea
              class="ba2-ta"
              id="f-note"
              rows="3"
              placeholder="e.g. Draft coming your way on Friday."
              value={c.note_for_brand}
              onchange={(e) => save("note_for_brand", val(e))}></textarea>
          </div>

          <!-- Automatic Stage Email Toggle Card -->
          <div class="ba2-card ba2-tglrow">
            <span class="ba2-ic"><Icon name="mail" /></span>
            <div class="ba2-tglbody">
              <b>Email brand on stage changes</b>
              <small class:missing={!c.contact_email}>
                {c.contact_email
                  ? `Sends to ${c.contact_email}`
                  : "No brand email added yet"}
              </small>
            </div>
            <input
              type="checkbox"
              class="tgl"
              checked={c.notify_brand}
              aria-label="Email the brand on stage changes"
              onchange={(e) =>
                save(
                  "notify_brand",
                  (e.currentTarget as HTMLInputElement).checked,
                )}
            />
          </div>
        </div>
      </section>

      <section
        data-g="brand"
        data-ic="doc"
        class="sec"
        id="sec-brief"
        hidden={!sh("brief")}
      >
        <h3 data-sum={sums.brief}>Brief</h3>
        {#if !["declined", "wrapped"].includes(c.stage)}
          <div class="sc-cta">
            <span class="sc-cta-ic"><Icon name="script" /></span>
            <span>
              <em class="sc-eb">AI · Reel script</em><b>
                {c.script
                  ? "Your Reel script"
                  : "Turn this brief into a Reel script"}
              </b><small>
                {c.script
                  ? `${c.script.scenes.length} scenes${c.script.hook ? ` · “${c.script.hook}”` : ""}`
                  : "Hooks, every scene with what to say, the must-says and a caption"}
              </small>
            </span>
            <button class="btn sm ai-btn" onclick={() => (scriptOpen = true)}>
              <Icon name="spark" />{c.script ? "Open" : "Write script"}
            </button>
          </div>
        {/if}
        {#if missingBrief.length && !["declined", "wrapped"].includes(c.stage)}
          <div class="date-sug brief-gap">
            <Icon name="alert" />
            <span>
              <b>
                Missing from the brief{c.brief_asked_at
                  ? ` · asked ${fmt(c.brief_asked_at.slice(0, 10))}`
                  : ""}
              </b><span class="bg-chips">
                {#each missingBrief as k (k)}<i>{BRIEF_NEEDS[k]}</i>{/each}
              </span>
            </span>
            {#if c.contact_email}<button
                class="btn sm"
                disabled={askBusy}
                onclick={askBrief}
              >
                {c.brief_asked_at ? "Ask again" : "Ask the brand"}
              </button>{/if}
          </div>
        {/if}
        {#key c.id}<BriefEditor
            value={c.brief_details ?? {}}
            idp="f"
            category={c.brand.category}
            onchange={saveBrief}
          />{/key}
        <div class="f" style="margin-top:12px">
          <label for="f-brief">Notes</label><textarea
            class="inp"
            id="f-brief"
            placeholder="Anything else from the brand"
            value={c.brief}
            onchange={(e) => save("brief", val(e))}></textarea>
        </div>
      </section>

      <section
        data-g="brand"
        data-ic="person"
        class="sec"
        id="sec-contact"
        hidden={!sh("contact")}
      >
        <h3 data-sum={sums.contact}>Brand contact</h3>
        <div class="fields">
          <div class="f">
            <label for="c-n">Name</label><input
              class="inp"
              id="c-n"
              autocomplete="off"
              placeholder="Brand contact name"
              value={c.contact_name}
              onchange={(e) => save("contact_name", val(e))}
            />
          </div>
          <div class="f">
            <label for="c-p">Phone</label><input
              class="inp"
              id="c-p"
              value={c.contact_phone}
              inputmode="tel"
              onchange={(e) => save("contact_phone", val(e))}
            />
          </div>
          <div class="f span2">
            <label for="c-e">Email</label>
            <input
              class="inp"
              id="c-e"
              value={c.contact_email}
              inputmode="email"
              onchange={(e) => {
                const v = val(e).trim().toLowerCase();
                if (v && !emailOk(v)) {
                  toast(
                    "That email doesn’t look right (like name@brand.com). Not saved.",
                    "alert",
                  );
                  (e.currentTarget as HTMLInputElement).value =
                    c?.contact_email ?? "";
                  return;
                }
                save("contact_email", v);
              }}
            />
          </div>
        </div>
        {#if waLink(c.contact_phone, "")}
          <a
            class="btn sm wa"
            style="margin-top:10px"
            href={waLink(c.contact_phone, statusMessage(c))}
            target="_blank"
            rel="noopener"
          >
            <Icon name="send" />WhatsApp {c.contact_name
              ? c.contact_name.split(" ")[0]
              : "them"} the status
          </a>
        {/if}
        <p class="hint" style="margin-top:10px">
          The brand signs in with this email to see their requests.
        </p>
      </section>

      <section
        data-g="more"
        data-ic="clock"
        class="sec"
        id="sec-activity"
        hidden={!sh("activity")}
      >
        <h3 data-sum={sums.act}>Activity</h3>
        <div class="act">
          {#each actDays as g, gi (g.day)}
            <div class="act-day" class:first={gi === 0}>
              <span class="act-d"><b>{g.d}</b><small>{g.m}</small></span>
              <ol>
                {#each g.items as ev, i (ev.id)}
                  {@const k = ev.text.match(/^([A-Z][A-Za-z ]{1,24}):\s+(.+)$/)}
                  <li class:now={gi === 0 && i === 0}>
                    <span class="act-t">
                      <time title={fmtTime(ev.at)}>
                        {clock(ev.at)}
                      </time>{#if k}<em>{k[1]}</em>{/if}
                    </span>
                    <span class="act-x">{k ? k[2] : ev.text}</span>
                  </li>
                {/each}
              </ol>
            </div>
          {/each}
        </div>
      </section>
      {#if page}
        <div class="more-row">
          <button class="btn" onclick={() => (showAll = !showAll)}>
            <Icon name={showAll ? "chevL" : "layers"} />{showAll
              ? "Show only what this stage needs"
              : "Show all details"}
          </button>
        </div>
      {/if}
    </div>

    <footer class="dr-f">
      <button
        class="btn"
        onclick={() =>
          c &&
          copyText(
            statusMessage(c),
            "Status message copied. Paste it in your DM or email.",
          )}
      >
        <Icon name="link" /><span class="nav-long">
          Copy status message
        </span><span class="nav-short">Copy status</span>
      </button>
      {#if page && next}<button
          class="btn grad m-next"
          onclick={() => next && runNext(next.key)}
        >
          <Icon name={next.icon} />{next.label}
        </button>{/if}
      <button class="btn primary" onclick={close}>
        {#if page}<span class="nav-long">Back to collabs</span><span
            class="nav-short"
          >
            Back
          </span>{:else}Done{/if}
      </button>
    </footer>
  {/if}
</aside>

{#if c && scriptOpen}<ScriptSheet
    {c}
    onclose={() => (scriptOpen = false)}
  />{/if}
{#if c && moreOpen}
  <div
    class="more-scrim"
    role="presentation"
    use:portal
    onclick={() => (moreOpen = false)}
  ></div>
  <div
    class="more-menu"
    role="menu"
    use:portal
    style="top:{moreAt.top}px;right:{moreAt.right}px"
  >
    {#if canPause}<button
        role="menuitem"
        onclick={() => ((moreOpen = false), life?.open("paused"))}
      >
        <Icon name="clock" />Pause collaboration
      </button>{/if}
    {#if canCancel}<button
        role="menuitem"
        class="mm-danger"
        onclick={() => ((moreOpen = false), life?.open("cancelled"))}
      >
        <Icon name="x" />Cancel collaboration
      </button>{/if}
    <button
      role="menuitem"
      onclick={() => ((moreOpen = false), (reportOpen = true))}
    >
      <Icon name="flag" />Report {c.brand.name}
    </button>
    <button role="menuitem" onclick={blockBrand}>
      <Icon name="ban" />Block {c.brand.name}
    </button>
  </div>
{/if}
{#if c && reportOpen}<ReportDialog
    side="creator"
    name={c.brand.name}
    target={{ collab_id: c.id }}
    onclose={() => (reportOpen = false)}
    ondone={(b) => b && reloadCollabs()}
  />{/if}
{#if c && quoteOpen}
  <QuoteDialog
    {c}
    base={quoteOpen.base}
    editing={quoteOpen.editing}
    preset={quoteOpen.preset}
    onclose={() => (quoteOpen = null)}
  />
{/if}
{#if liveOpen && c}
  <GoLiveSheet
    {c}
    mode={liveOpen}
    onclose={() => (liveOpen = null)}
    onmore={(draft) => {
      liveOpen = null;
      invoiceOpen = { editing: draft };
    }}
  />
{/if}
{#if c && invoiceOpen}
  <InvoiceDialog
    {c}
    editing={invoiceOpen.editing}
    onclose={() => (invoiceOpen = null)}
  />
{/if}
{#if paymentOpen}
  <PaymentDialog inv={paymentOpen} onclose={() => (paymentOpen = null)} />
{/if}

<style>
  /* Hide legacy stacked mobile jump/stage/fold rows when the new Collab Details concept is active */
  .dr-b.has-cockpit > :global(.cx-nav),
  .dr-b.has-cockpit > :global(.next-bar),
  .dr-b.has-cockpit > :global(.fold-hd),
  .dr-b.has-cockpit > :global(section.sec:not(.open)),
  .dr-b.has-cockpit > :global(.sec-wrap:not(:has(.sec.open))),
  .dr-b.has-cockpit > :global(.dr-all) {
    display: none !important;
  }

  .df-via {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    border: 1px solid var(--line-strong);
    background: var(--surface-2);
  }
  .df-via button {
    min-height: 38px;
    padding: 7px 4px;
    border: 0;
    border-right: 1px solid var(--line);
    background: transparent;
    color: var(--ink-2);
    font: 700 10.5px/1 var(--f-body, inherit);
    letter-spacing: 0.06em;
    text-transform: uppercase;
    cursor: pointer;
  }
  .df-via button:last-child {
    border-right: 0;
  }
  .df-via button.on {
    background: var(--ink);
    color: var(--bg);
    box-shadow: inset 0 -3px 0 var(--g2);
  }
  .df-off {
    display: flex;
    align-items: flex-start;
    gap: 10px;
    padding: 12px;
    border-radius: 12px;
    background: color-mix(in oklab, var(--g1) 10%, var(--surface-2));
    border: 1px solid color-mix(in oklab, var(--g1) 32%, var(--line));
  }
  .df-off :global(.ic) {
    width: 17px;
    height: 17px;
    color: var(--g1);
    flex: none;
    margin-top: 2px;
  }
  .df-off b {
    display: block;
    font-size: 13.5px;
    color: var(--ink);
  }
  .df-off small {
    display: block;
    margin-top: 2px;
    font-size: 12.5px;
    line-height: 1.4;
    color: var(--ink-2);
  }
  .df-via-pill {
    padding: 2px 8px;
    border-radius: 99px;
    font: 700 10.5px/1.2 var(--f-mono, ui-monospace, monospace);
    color: var(--g1);
    background: color-mix(in oklab, var(--g1) 13%, transparent);
    border: 1px solid color-mix(in oklab, var(--g1) 34%, var(--line));
  }
  .df-dec {
    margin-top: 10px;
    padding: 10px 11px;
    border-radius: 12px;
    background: var(--surface-2);
    border: 1px solid var(--line);
    display: grid;
    gap: 8px;
  }
  .df-dec small {
    font-size: 12px;
    color: var(--ink-3);
  }
  .df-dec-acts {
    display: flex;
    gap: 8px;
    flex-wrap: wrap;
  }
  .df-dec-ok,
  .df-dec-chg {
    flex: 1;
    min-height: 36px;
    padding: 0 11px;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 6px;
    font: 600 12.5px var(--f-body, inherit);
    cursor: pointer;
  }
  .df-dec-ok {
    border-radius: 0;
    border: 1px solid var(--ink);
    background: var(--ink);
    color: var(--bg);
    box-shadow: 2.5px 2.5px 0 var(--ok);
  }
  .df-dec-chg {
    border-radius: 9px;
    border: 1px solid var(--line-strong);
    background: var(--surface);
    color: var(--ink);
  }
  .df-dec-ok :global(.ic),
  .df-dec-chg :global(.ic) {
    width: 14px;
    height: 14px;
  }
  .df-dec-form {
    display: flex;
    gap: 8px;
    align-items: center;
  }
  .df-dec-form .inp {
    flex: 1;
    min-width: 0;
  }

  /* Redesigned Brand Access Sheet */
  .ba2-stack {
    display: flex;
    flex-direction: column;
    gap: 14px;
    padding-top: 4px;
  }
  .ba2-card {
    display: grid;
    gap: 11px;
    padding: 15px;
    border-radius: 18px;
    border: 1px solid rgba(255, 255, 255, 0.09);
    background: var(--paper, var(--surface));
  }
  .ba2-card.hero {
    border-color: rgba(156, 123, 255, 0.28);
    background: radial-gradient(
        120% 85% at 0% 0%,
        rgba(156, 123, 255, 0.16),
        transparent 60%
      ),
      radial-gradient(
        90% 80% at 100% 100%,
        rgba(242, 90, 144, 0.1),
        transparent 55%
      ),
      var(--paper, var(--surface));
  }
  .ba2-top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }
  .ba2-eb {
    font-family: var(--mono);
    font-size: 10.5px;
    font-weight: 700;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: var(--ink-3);
  }
  .ba2-meta {
    font-size: 11.5px;
    color: var(--ink-3);
  }
  .ba2-pill {
    font-family: var(--mono);
    font-size: 10px;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.08em;
    padding: 3px 9px;
    border-radius: 999px;
    border: 1px solid rgba(156, 123, 255, 0.3);
    background: rgba(156, 123, 255, 0.12);
    color: #d6c8ff;
  }
  .ba2-pill.ok {
    border-color: rgba(74, 222, 128, 0.32);
    background: rgba(74, 222, 128, 0.12);
    color: #7ee8a5;
  }
  .ba2-desc {
    margin: 0;
    font-size: 13.5px;
    line-height: 1.5;
    color: var(--ink-2);
  }
  .ba2-url {
    display: flex;
    align-items: center;
    gap: 8px;
    padding: 8px 10px;
    border-radius: 11px;
    border: 1px solid rgba(255, 255, 255, 0.1);
    background: rgba(13, 10, 14, 0.65);
  }
  .ba2-url > :global(.ic) {
    width: 14px;
    height: 14px;
    flex: none;
    color: #c8b6ff;
  }
  .ba2-url > span {
    flex: 1;
    min-width: 0;
    font-family: var(--mono);
    font-size: 11.5px;
    color: var(--ink-2);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .ba2-url a {
    flex: none;
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 4px 9px;
    border-radius: 8px;
    background: rgba(156, 123, 255, 0.16);
    color: #e2d8ff;
    font-size: 12px;
    font-weight: 600;
    text-decoration: none;
  }
  .ba2-url a :global(.ic) {
    width: 13px;
    height: 13px;
  }
  .ba2-acts {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }
  .ba2-neo {
    flex: 1 1 130px;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 7px;
    height: 40px;
    padding: 0 14px;
    border: 0;
    border-radius: 0;
    background: var(--ink);
    color: var(--bg);
    font: 700 13.5px/1 var(--f-sans, inherit);
    box-shadow: 3px 3px 0 var(--g2);
    cursor: pointer;
  }
  .ba2-neo :global(.ic) {
    width: 14px;
    height: 14px;
  }
  .ba2-btn {
    flex: 1 1 100px;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 6px;
    height: 40px;
    padding: 0 12px;
    border-radius: 10px;
    border: 1px solid rgba(255, 255, 255, 0.13);
    background: rgba(255, 255, 255, 0.04);
    color: var(--ink);
    font-size: 13px;
    font-weight: 600;
    cursor: pointer;
  }
  .ba2-btn.pri {
    border-color: rgba(156, 123, 255, 0.36);
    background: rgba(156, 123, 255, 0.15);
    color: #e2d8ff;
  }
  .ba2-btn:disabled {
    opacity: 0.55;
    cursor: wait;
  }
  .ba2-btn :global(.ic) {
    width: 14px;
    height: 14px;
  }
  .ba2-subhint {
    font-size: 12px;
    color: var(--ink-3);
  }

  .ba2-chips {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }
  .ba2-chip {
    padding: 5px 10px;
    border-radius: 999px;
    border: 1px solid rgba(255, 255, 255, 0.1);
    background: rgba(255, 255, 255, 0.04);
    color: var(--ink-2);
    font-size: 12px;
    font-weight: 500;
    cursor: pointer;
  }
  .ba2-chip.on {
    border-color: rgba(242, 90, 144, 0.48);
    background: rgba(242, 90, 144, 0.14);
    color: #fbcfe8;
  }
  .ba2-ta {
    width: 100%;
    box-sizing: border-box;
    padding: 12px 13px;
    border-radius: 12px;
    border: 1px solid rgba(255, 255, 255, 0.12);
    background: rgba(13, 10, 14, 0.65);
    color: var(--ink);
    font: 400 14px/1.5 var(--f-sans, inherit);
    resize: vertical;
    outline: none;
  }
  .ba2-ta:focus {
    border-color: rgba(156, 123, 255, 0.55);
  }

  .ba2-tglrow {
    display: flex;
    align-items: center;
    gap: 12px;
  }
  .ba2-ic {
    flex: none;
    display: grid;
    place-items: center;
    width: 38px;
    height: 38px;
    border-radius: 11px;
    background: rgba(156, 123, 255, 0.14);
    border: 1px solid rgba(156, 123, 255, 0.28);
    color: #c8b6ff;
  }
  .ba2-ic :global(.ic) {
    width: 17px;
    height: 17px;
  }
  .ba2-tglbody {
    flex: 1;
    min-width: 0;
    display: grid;
    gap: 2px;
  }
  .ba2-tglbody b {
    font-size: 14.5px;
    color: var(--ink);
  }
  .ba2-tglbody small {
    font-size: 12.5px;
    color: var(--ink-2);
  }
  .ba2-tglbody small.missing {
    color: #ffc896;
  }

  @media (max-width: 900px) {
    :global(.drawer.as-page section.sec.open) {
      overscroll-behavior: contain;
      overflow-anchor: none;
      transition: none !important;
    }
  }
</style>
