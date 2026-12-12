<script lang="ts">
	import { portal } from '../portal';
	import { onMount } from 'svelte';
	import { createCollab, loadLeads, studio } from '../studio.svelte';
	import { supabase } from '../supabase';
	import { parseDm } from '../parseDm';
	import { toast, ui } from '../ui.svelte';
	import { askAi, mergeDm, shrinkImage, type DmFields, type DmRead } from '../ai';
	import { delivText, emailOk, errMessage, inr, iso, KINDS, parse, rel, todayIso, TYPE_LABEL, USAGE, usageOption } from '../util';
	import type { CollabType } from '../types';
	import AiThinking from './AiThinking.svelte';
	import DatePicker from './DatePicker.svelte';
	import Icon from './Icon.svelte';
	import Select from './Select.svelte';
	import { canSpeak, listen as hear, type Listening } from '../speak';
	import { readDmOnDevice } from '../onDevice';

	// "Add a collab" in short steps: (her own message, when she starts from nothing) → what they're asking (read by
	// the AI from the DM, a line to tap for anything that's wrong) → the deal → when it goes live, then add. A DM
	// "Add" opens straight on what they're asking, already being read.
	let name = $state('');
	// Text shared into the app, or a DM's chat, arrives here once.
	const startText = ui.pasteText;
	let pasted = $state(startText);
	ui.pasteText = '';
	const fromIg = ui.fromIg;
	ui.fromIg = '';
	// From an Instagram chat: its account names the brand when the message itself doesn't.
	const igUser = (ui.fromIgUser ?? '').replace(/^@/, '');
	const igName = ui.fromIgName ?? '';
	ui.fromIgUser = ui.fromIgName = '';
	const igBrand = igUser ? (studio.brands.find((b) => (b.instagram ?? '').toLowerCase() === igUser.toLowerCase())?.name ?? (igName || igUser.replace(/[._]+/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase()).trim())) : '';
	const shared = ui.pasteImage;
	const sharedAudio = ui.pasteAudio;
	type Step = 'paste' | 'ask' | 'deal' | 'when';
	let step = $state<Step>(startText.trim() || shared || sharedAudio || fromIg ? 'ask' : 'paste');
	const STEPS: Step[] = ['ask', 'deal', 'when'];
	const at = $derived(STEPS.indexOf(step));
	let nameTouched = $state(false);
	let busy = $state(false);
	let box = $state<HTMLTextAreaElement>();
	let body = $state<HTMLDivElement>();

	onMount(() => {
		const root = document.documentElement;
		const b = document.body;
		const overflow = root.style.overflow;
		const bodyOverflow = b.style.overflow;
		root.style.overflow = 'hidden';
		b.style.overflow = 'hidden';
		if (!matchMedia('(max-width: 760px)').matches && step === 'paste') {
			box?.focus({ preventScroll: true });
		}
		// Keep #nc-paste focus from scrolling the title out of .nc-body while the mobile keyboard animates open
		const onFocusIn = (e: FocusEvent) => {
			if (e.target === box && body) {
				body.scrollTop = 0;
				requestAnimationFrame(() => { if (body) body.scrollTop = 0; });
				setTimeout(() => { if (body) body.scrollTop = 0; }, 120);
			}
		};
		body?.addEventListener('focusin', onFocusIn);
		// A screenshot or WhatsApp voice note shared into the app (Android Share): read it straight away.
		ui.pasteImage = null;
		ui.pasteAudio = null;
		if (shared) shrinkImage(shared).then((img) => readWithAi(img), (err) => toast((err as Error).message, 'alert'));
		else if (sharedAudio) readAudioFile(sharedAudio);
		// A DM or pasted message: read it at once, so the details are there when she looks.
		else if (startText.trim().length > 20) readWithAi();
		return () => {
			body?.removeEventListener('focusin', onFocusIn);
			root.style.overflow = overflow;
			b.style.overflow = bodyOverflow;
		};
	});
	const close = () => (ui.newCollab = false);
	function go(s: Step) {
		if (s !== 'ask' && s !== 'paste') seed();
		step = s;
		body?.scrollTo({ top: 0 });
	}

	// One-tap paste from the clipboard (copied from WhatsApp, Instagram or email).
	const canPaste = typeof navigator !== 'undefined' && !!navigator.clipboard?.readText;
	async function pasteClip() {
		try {
			const t = await navigator.clipboard.readText();
			if (t.trim()) pasted = t;
		} catch {
			box?.focus();
		}
	}

	// Read the message as she types or pastes it (plain rules), with what the AI read on top.
	// What the AI read: each separate collab in the message (an agency often asks for two brands at once), and the
	// agency when one wrote for its client. She adds them one after another; "which" is the one on screen.
	let reads = $state<DmFields[]>([]);
	let agencyRead = $state('');
	let which = $state(0);
	let addedIds = $state<string[]>([]);
	const many = $derived(reads.length > 1);
	let aiBusy = $state(false);
	let aiNote = $state('');
	// The plain-words reader sees the whole message as one, so with several collabs only the AI's split is used.
	const parsed = $derived(many ? mergeDm(null, reads[which] ?? null) : mergeDm(pasted.trim().length > 10 ? parseDm(pasted, studio.settings?.handle ?? '') : null, reads[0] ?? null));
	function useRead(r: DmRead) {
		reads = r.collabs;
		agencyRead = r.agency;
		if (!agencyTouched && r.agency) agency = r.agency;
	}
	async function readWithAi(image?: string) {
		aiBusy = true;
		aiNote = image ? 'Reading the screenshot…' : 'Reading their messages…';
		// Text: the AI built into this device first (free, private, works offline), then the cloud.
		if (!image) {
			const f = await readDmOnDevice(pasted, studio.settings?.handle ?? '');
			if (f) {
				useRead(f);
				aiNote = '';
				aiBusy = false;
				return;
			}
		}
		try {
			const r = await askAi<{ transcript: string; fields: DmFields; collabs?: DmFields[]; agency?: string }>('dm', { text: image ? '' : pasted, image: image ?? '', handle: studio.settings?.handle ?? '' });
			if (r.transcript) pasted = r.transcript;
			useRead({ agency: String(r.agency ?? r.fields?.agency ?? ''), collabs: r.collabs?.length ? r.collabs : r.fields ? [r.fields] : [] });
		} catch (e) {
			toast((e as Error).message, 'alert');
		}
		aiNote = '';
		aiBusy = false;
	}
	// Speak the details instead of typing ("Lumière, 30k, ek reel aur teen stories, 25 tak").
	let speaking = $state(false);
	let rec: Listening | null = null;
	const speakable = canSpeak();
	function speak() {
		if (speaking) return rec?.stop();
		const before = pasted.trim();
		const join = (t: string) => (before ? `${before}\n${t}` : t);
		speaking = true;
		rec = hear({
			onText: (t) => (pasted = join(t)),
			onWorking: () => (aiNote = 'Writing out what you said…'),
			onDone: (t) => {
				speaking = false;
				aiNote = '';
				if (t) pasted = join(t);
			},
			onError: (m) => {
				speaking = false;
				aiNote = '';
				toast(m, 'alert');
			}
		});
	}
	let shotInput = $state<HTMLInputElement>();
	let audioInput = $state<HTMLInputElement>();
	async function pickShot(e: Event) {
		const f = (e.currentTarget as HTMLInputElement).files?.[0];
		if (!f) return;
		go('ask');
		try {
			await readWithAi(await shrinkImage(f));
		} catch (err) {
			toast((err as Error).message, 'alert');
		}
		(e.currentTarget as HTMLInputElement).value = '';
	}
	function audioMimeOf(f: File): string {
		if (f.type && f.type.startsWith('audio/')) return f.type.split(';')[0];
		const ext = (f.name.split('.').pop() ?? '').toLowerCase();
		if (ext === 'opus' || ext === 'ogg') return 'audio/ogg';
		if (ext === 'm4a' || ext === 'mp4') return 'audio/mp4';
		if (ext === 'mp3') return 'audio/mpeg';
		if (ext === 'wav') return 'audio/wav';
		if (ext === 'aac') return 'audio/aac';
		if (ext === 'amr') return 'audio/amr';
		return 'audio/ogg';
	}
	async function readAudioFile(f: File) {
		if (f.size > 4_800_000) {
			toast('That voice note is too large (max ~4.5 MB / 5 min). Trim or split it.', 'alert');
			return;
		}
		aiBusy = true;
		aiNote = 'Listening to the voice note…';
		try {
			const audio = await new Promise<string>((res, rej) => {
				const r = new FileReader();
				r.onload = () => res(String(r.result ?? ''));
				r.onerror = () => rej(new Error("Couldn't read that audio file."));
				r.readAsDataURL(f);
			});
			const { text } = await askAi<{ text: string }>('voice', { audio, mime: audioMimeOf(f) });
			const clean = (text ?? '').trim();
			if (!clean) {
				toast("Couldn't hear any speech in that voice note.", 'alert');
				aiNote = '';
				aiBusy = false;
				return;
			}
			const before = pasted.trim();
			pasted = before ? `${before}\n${clean}` : clean;
			await readWithAi();
		} catch (err) {
			toast((err as Error).message, 'alert');
			aiNote = '';
			aiBusy = false;
		}
	}
	async function pickAudio(e: Event) {
		const f = (e.currentTarget as HTMLInputElement).files?.[0];
		if (!f) return;
		go('ask');
		await readAudioFile(f);
		(e.currentTarget as HTMLInputElement).value = '';
	}
	function fromPaste() {
		if (pasted.trim().length > 20 && !reads.length && !aiBusy) readWithAi();
		go('ask');
	}
	$effect(() => {
		if (nameTouched) return;
		if (parsed?.brand) name = studio.brands.find((b) => b.name.toLowerCase() === parsed.brand.toLowerCase())?.name ?? parsed.brand;
		else if (igBrand && !name && !agencyRead) name = igBrand;
	});
	// The agency, when a marketing or PR agency wrote for the brand: kept on the collab beside the brand.
	let agency = $state('');
	let agencyTouched = $state(false);
	let agencyOpen = $state(false);
	const known = $derived(!!name.trim() && studio.brands.some((b) => b.name.toLowerCase() === name.trim().toLowerCase()));

	// The deal she's adding: what they asked for until she moves on from the first step, hers after that.
	let seeded = $state(false);
	const f = $state({ type: 'paid' as CollabType, deliv: [{ kind: 'Reel', qty: 1 }] as { kind: string; qty: number }[], fee: 0, product: '', productValue: 0, kind: 'product' as 'product' | 'experience', usage: 'Organic only', live: '', draft: '', agreed: true, someday: false });
	function seed() {
		if (seeded) return;
		seeded = true;
		const p = parsed;
		if (!p) return;
		if (p.type) f.type = p.type;
		if (p.deliverables.length) {
			const byKind = new Map<string, number>();
			for (const d of p.deliverables) {
				if (!d?.kind) continue;
				const n = Math.round(Number(d.qty)) || 0;
				if (n > 0) byKind.set(d.kind, Math.min(20, (byKind.get(d.kind) ?? 0) + n));
			}
			if (byKind.size) f.deliv = [...byKind].map(([kind, qty]) => ({ kind, qty }));
		}
		f.fee = p.fee || 0;
		f.product = p.product || '';
		f.productValue = p.productValue || 0;
		if (p.usage && USAGE.includes(p.usage)) f.usage = p.usage;
		if (p.preferredLive && p.preferredLive >= todayIso()) setLive(p.preferredLive);

		if (EXP.test(f.product)) f.kind = 'experience';
		// "Let's do it later", with no date: starts as Someday (she can change it).
		if (!p.preferredLive && SOMEDAY.test(pasted)) {
			f.agreed = false;
			f.someday = true;
		}
	}
	const asked = $derived(
		seeded
			? { type: f.type as CollabType | null, deliv: f.deliv.filter((d) => d.qty > 0), fee: f.fee, product: f.product, live: f.live, usage: f.usage }
			: { type: parsed?.type ?? null, deliv: parsed?.deliverables ?? [], fee: parsed?.fee ?? 0, product: parsed?.product ?? '', live: parsed?.preferredLive ?? '', usage: parsed?.usage ?? '' }
	);
	const day = (d: string) => (d ? parse(d).toLocaleDateString('en-IN', { weekday: 'short', day: 'numeric', month: 'short' }) : '');
	type Line = { k: string; v: string; to: Step; money?: boolean };
	const lines = $derived<Line[]>([
		{ k: 'Content', v: asked.deliv.length ? delivText(asked.deliv) : '', to: 'deal' },
		{ k: 'Paid or barter', v: asked.type ? TYPE_LABEL[asked.type] : '', to: 'deal' },
		...(asked.type === 'barter' ? [] : [{ k: 'Budget', v: asked.fee ? inr(asked.fee) : '', to: 'deal' as Step, money: true }]),
		...(asked.type === 'barter' || asked.type === 'hybrid' ? [{ k: 'Product', v: asked.product, to: 'deal' as Step }] : []),
		{ k: 'Go live by', v: day(asked.live), to: 'when' },
		{ k: 'Usage rights', v: asked.usage ? usageOption(asked.usage) : '', to: 'deal' }
	]);

	// The deal step.
	const paidPart = $derived(f.type !== 'barter');
	const productPart = $derived(f.type !== 'paid');
	// A stay, a meal or an event typed in picks "An experience" until she taps a choice herself.
	const EXP = /\b(stay|night|hotel|resort|villa|homestay|dinner|lunch|brunch|meal|buffet|spa|massage|salon|experience|event|show|ticket|tour|trip|session)\b/i;
	let kindTapped = false;
	const SOMEDAY = /\b(later|in (the )?future|next (month|quarter|year|season)|sometime|some time|will (let you know|get back|reach out|connect)|keep you posted|not (right )?now|no dates? yet|on hold|after (diwali|the festive season|our launch|launch))\b/i;
	const more = $derived(KINDS.filter((k) => !f.deliv.some((d) => d.kind === k)));
	const qty = (kind: string, by: number) => {
		const d = f.deliv.find((x) => x.kind === kind);
		if (d) d.qty = Math.max(0, Math.min(20, d.qty + by));
	};
	const rates = $derived((studio.settings?.rates ?? {}) as Record<string, number>);
	const rateCard = $derived(f.deliv.reduce((a, d) => a + (Number(rates[d.kind]) || 0) * d.qty, 0));

	// The dates step: the brand's date (when they gave one), a week or two out, or any day; the draft three days before.
	let draftTouched = $state(false);
	let pickLive = $state(false);
	let pickDraft = $state(false);
	function setLive(d: string) {
		f.live = d;
		if (!draftTouched && d) {
			const x = parse(d);
			x.setDate(x.getDate() - 3);
			f.draft = iso(x) < todayIso() ? todayIso() : iso(x);
		}
	}
	const liveChoices = $derived(
		[
			...(parsed?.preferredLive && parsed.preferredLive >= todayIso() ? [{ d: parsed.preferredLive, l: `${day(parsed.preferredLive)} · they asked` }] : []),
			{ d: rel(7), l: day(rel(7)) },
			{ d: rel(14), l: day(rel(14)) }
		]
			.filter((x, i, all) => all.findIndex((y) => y.d === x.d) === i)
			.sort((a, b) => a.d.localeCompare(b.d))
	);

	// A reply in the Instagram chat as she adds it (they wrote in the last 24 hours, so it can go).
	let reply = $state(false);
	let replyText = $state('');
	let replyTouched = false;
	$effect(() => {
		if (replyTouched || step !== 'when') return;
		const who = (parsed?.contact ?? '').split(' ')[0];
		const what = [delivText(f.deliv.filter((d) => d.qty > 0)), paidPart && f.fee ? `for ${inr(f.fee)}` : '', f.live ? `live on ${day(f.live)}` : ''].filter(Boolean).join(' ');
		replyText = many
			? `Hi${who ? ' ' + who : ''}! Thanks for these. Happy to work on ${reads.map((r) => r.brand).filter(Boolean).join(' and ') || 'both'}. I'll send the details for each shortly.`
			: f.someday ? `Hi${who ? ' ' + who : ''}! Thanks for thinking of me. I'd love to do this whenever you're ready, just let me know.`
			: f.agreed ? `Hi${who ? ' ' + who : ''}! Happy to do this: ${what}. I'll send the details shortly.` : `Hi${who ? ' ' + who : ''}! Thanks for reaching out, I'd love to work on this. Let me send you my quote shortly.`;
	});

	async function notCollab() {
		if (!fromIg) return close();
		const { error } = await supabase.rpc('ig_not_collab', { p_igsid: fromIg });
		if (error) return toast(errMessage(error), 'alert');
		loadLeads();
		toast('Removed. Their messages will stay out of the app.', 'check');
		close();
	}

	async function add() {
		if (!name.trim()) return go('ask');
		seed();
		busy = true;
		const p = parsed;
		const deliv = f.deliv.filter((d) => d.qty > 0);
		const c = await createCollab(name, {
			collab: {
				contact_name: p?.contact ?? '',
				contact_email: p && emailOk(p.email) ? p.email : '',
				contact_phone: p?.phone ?? '',
				type: f.type,
				fee: paidPart ? Math.max(0, Number(f.fee) || 0) : 0,
				product: productPart ? f.product : '',
				product_value: productPart ? Math.max(0, Number(f.productValue) || 0) : 0,
				barter_kind: productPart ? f.kind : 'product',
				preferred_live: p?.preferredLive || null,
				usage: f.usage,
				brief: p?.brief ?? '',
				live_date: f.someday ? null : f.live || null,
				draft_date: f.someday ? null : f.draft || null,
				stage: f.agreed && !f.someday ? 'confirmed' : 'negotiating',
				// Might happen, no date yet: kept on the Someday list, out of Today and the reminders.
				someday: f.someday,
				via_agency: agency.trim()
			},
			deliverables: deliv.length ? deliv : [{ kind: 'Reel', qty: 1 }],
			instagram: p?.instagram || igUser
		});
		const last = !many || which >= reads.length - 1;
		if (c && fromIg && !addedIds.length) await supabase.from('ig_threads').update({ collab_id: c.id }).eq('igsid', fromIg);
		if (c && fromIg && last) {
			// The reply goes in the background: the collab opens straight away.
			if (reply && replyText.trim())
				supabase.functions
					.invoke('instagram-dm', { body: { igsid: fromIg, text: replyText.trim() } })
					.then(({ error }) => error && toast("The Instagram reply didn't go: reply from the chat.", 'alert'));
		}
		busy = false;
		if (!c) return;
		addedIds = [...addedIds, c.id];
		if (!last) {
			// The next collab in the same message: a fresh sheet, filled from what was read for it.
			toast(`${name.trim()} added. Next: ${reads[which + 1]?.brand || 'the next one'}`, 'check');
			which++;
			seeded = false;
			nameTouched = false;
			draftTouched = false;
			pickLive = pickDraft = false;
			Object.assign(f, { type: 'paid', deliv: [{ kind: 'Reel', qty: 1 }], fee: 0, product: '', productValue: 0, kind: 'product', usage: 'Organic only', live: '', draft: '', agreed: true, someday: false });
			name = '';
			go('ask');
			return;
		}
		close();
		ui.openCollab = c.id;
	}
	const canNext = $derived(step === 'paste' ? !!(name.trim() || pasted.trim()) : step === 'ask' ? !!name.trim() : true);
	function next() {
		if (step === 'paste') return fromPaste();
		if (step === 'ask') return go('deal');
		if (step === 'deal') return go('when');
		return add();
	}
	const back = () => go(step === 'when' ? 'deal' : step === 'deal' ? 'ask' : 'paste');
	let showChat = $state(false);
	let brandOpen = $state(false);
	let brandBlurTimer: ReturnType<typeof setTimeout> | null = null;
	const brandMatches = $derived.by(() => {
		const q = name.trim().toLowerCase();
		const list = studio.brands;
		const filtered = q
			? list.filter((b) => b.name.toLowerCase().includes(q))
			: list;
		return filtered.filter((b) => b.name.toLowerCase() !== q).slice(0, 6);
	});
	function openBrandMenu() {
		if (brandBlurTimer) clearTimeout(brandBlurTimer);
		brandOpen = true;
	}
	function closeBrandMenuSoon() {
		if (brandBlurTimer) clearTimeout(brandBlurTimer);
		brandBlurTimer = setTimeout(() => { brandOpen = false; }, 140);
	}
	function pickBrand(brandName: string) {
		if (brandBlurTimer) clearTimeout(brandBlurTimer);
		name = brandName;
		nameTouched = true;
		brandOpen = false;
	}
	function clearBrand() {
		name = '';
		nameTouched = true;
		brandOpen = true;
	}
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && close()} />

<div class="dialog-scrim nc-scrim" role="presentation" use:portal onclick={(e) => e.target === e.currentTarget && close()}>
	<div class="dialog nc" role="dialog" aria-modal="true" aria-labelledby="nc-title">
		<header class="nc-top">
			{#if step !== 'ask' && step !== 'paste'}<button type="button" class="nc-ib" aria-label="Back" onclick={back}><Icon name="chevL" /></button>{:else if step === 'ask' && !fromIg && !shared}<button type="button" class="nc-ib" aria-label="Back" onclick={back}><Icon name="chevL" /></button>{/if}
			{#if at >= 0}
				<div class="nc-prog" aria-label="Step {at + 1} of 3">{#each STEPS as s, i (s)}<i class:done={i < at} class:on={i === at}></i>{/each}</div>
				<span class="nc-eb">{at + 1} of 3</span>
			{:else}<span class="nc-eb nc-grow">New collab</span>{/if}
			<button type="button" class="nc-ib" aria-label="Close" onclick={close}><Icon name="x" /></button>
		</header>

		<div class="nc-body" bind:this={body}>
			{#if step === 'paste'}
				<h2 id="nc-title" class="nc-h">Add a <em class="nc-grad">collab</em></h2>
				<p class="nc-sub">Paste their DM or email, upload a screenshot or WhatsApp voice note, or speak. The details fill in for you.</p>
				<div class="nc-compose">
					<label for="nc-paste" class="sr">Their message (optional)</label>
					<textarea id="nc-paste" rows="8" placeholder={'Hi! I’m Asha from Lumière Skin. We’d love 1 reel + 3 stories for our Vitamin C launch, budget ₹30k, live by 25th…'} bind:value={pasted} bind:this={box}></textarea>
					<div class="nc-tools">
						<button type="button" class="nc-pill ai" disabled={aiBusy} onclick={() => shotInput?.click()}><Icon name="image" />Screenshot</button>
						<button type="button" class="nc-pill ai" disabled={aiBusy} onclick={() => audioInput?.click()} title="Upload a WhatsApp or voice recording"><Icon name="clip" />Voice note</button>
						{#if speakable}<button type="button" class="nc-pill ai" class:rec={speaking} disabled={aiBusy && !speaking} onclick={speak} aria-label={speaking ? 'Stop listening' : 'Speak the details'}><Icon name="mic" />{speaking ? 'Stop' : 'Speak'}</button>{/if}
						{#if canPaste}<button type="button" class="nc-pill" onclick={pasteClip}><Icon name="copy" />Paste</button>{/if}
						<input type="file" accept="image/*" hidden bind:this={shotInput} onchange={pickShot} />
						<input type="file" accept="audio/*,.ogg,.opus,.m4a,.aac,.mp3,.wav,.amr" hidden bind:this={audioInput} onchange={pickAudio} />
					</div>
				</div>
				{#if aiNote}<p class="nc-note"><AiThinking label={aiNote.replace('…', '')} /></p>{/if}
				<label for="nc-brand" class="nc-lbl">Brand</label>
				<div class="nc-bwrap">
					<input
						class="nc-brand"
						id="nc-brand"
						placeholder="Brand name"
						autocomplete="off"
						autocorrect="off"
						spellcheck="false"
						bind:value={name}
						onfocus={openBrandMenu}
						onblur={closeBrandMenuSoon}
						oninput={() => { nameTouched = true; openBrandMenu(); }}
					/>
					{#if name.trim()}
						<button type="button" class="nc-bclear" aria-label="Clear brand" onmousedown={(e) => e.preventDefault()} onclick={clearBrand}><Icon name="x" /></button>
					{/if}
				</div>
				{#if brandOpen && brandMatches.length}
					<div class="nc-bsug" role="listbox" aria-label="Saved brands">
						{#each brandMatches as b (b.id)}
							<button type="button" class="nc-bsug-it" role="option" aria-selected={false} onmousedown={(e) => e.preventDefault()} onclick={() => pickBrand(b.name)}>
								<span>{b.name}</span>
								<small>Saved</small>
							</button>
						{/each}
					</div>
				{/if}
				{#if !brandOpen && !name.trim() && studio.brands.length}
					<div class="nc-quick">
						<span class="nc-qlbl">Recent brands</span>
						<div class="nc-qchips">
							{#each studio.brands.slice(0, 6) as b (b.id)}
								<button type="button" class="nc-qchip" onclick={() => pickBrand(b.name)}>{b.name}</button>
							{/each}
						</div>
					</div>
				{/if}
			{:else if step === 'ask'}
				<div class="nc-head">
					<span class="nc-eb">New collab{fromIg ? ' · from Instagram' : ''}</span>
					<h2 id="nc-title" class="nc-h">{#if name.trim()}{name.trim()} wants <em class="nc-grad">a collab</em>{:else}What they're <em class="nc-grad">asking</em>{/if}</h2>
				</div>
				{#if igUser || pasted.trim()}
					<div class="nc-from">
						<span class="nc-av" aria-hidden="true">{(name || igUser || '?').trim().charAt(0).toUpperCase()}</span>
						<span class="nc-who"><b>{igUser ? '@' + igUser : 'Their message'}</b><small>{fromIg ? 'Instagram DM' : 'pasted'}</small></span>
						{#if pasted.trim()}<button type="button" class="nc-link" aria-expanded={showChat} onclick={() => (showChat = !showChat)}>{showChat ? 'Hide chat' : 'Read chat'}</button>{/if}
					</div>
					{#if showChat}<pre class="nc-chat">{pasted.trim()}</pre>{/if}
				{/if}
				{#if many}
					<div class="nc-multi" role="group" aria-label="Collabs in this message">
						<p><b>{reads.length} collabs in this message.</b> Add them one by one.</p>
						<div class="nc-chips">
							{#each reads as r, i (i)}<span class="nc-opt sm" class:on={i === which} class:done={i < which} aria-current={i === which ? 'step' : undefined}>{#if i < which}<Icon name="check" />{:else}{i + 1}.{/if} {r.brand || `Collab ${i + 1}`}</span>{/each}
						</div>
					</div>
				{/if}
				<div class="nc-card">
					<div class="nc-card-h"><Icon name="spark" /><span class="nc-eb">What they're asking</span>{#if aiBusy}<span class="nc-reading"><AiThinking label="Reading" /></span>{/if}</div>
					{#each lines as l (l.k)}
						<button type="button" class="nc-line" onclick={() => go(l.to)}>
							<span class="nc-k">{l.k}</span>
							{#if l.v}<span class="nc-v" class:money={l.money}>{l.v}</span><span class="nc-ok" aria-hidden="true"><Icon name="check" /></span>
							{:else}<span class="nc-v miss">Not mentioned</span><span class="nc-add">Add</span>{/if}
						</button>
					{/each}
				</div>
				<p class="nc-hint">Tap any line to change it. Nothing is sent to the brand.</p>
				<label for="nc-brand2" class="nc-lbl">Brand</label>
				<div class="nc-bwrap">
					<input
						class="nc-brand"
						id="nc-brand2"
						placeholder="Brand name"
						autocomplete="off"
						autocorrect="off"
						spellcheck="false"
						bind:value={name}
						onfocus={openBrandMenu}
						onblur={closeBrandMenuSoon}
						oninput={() => { nameTouched = true; openBrandMenu(); }}
					/>
					{#if name.trim()}
						<button type="button" class="nc-bclear" aria-label="Clear brand" onmousedown={(e) => e.preventDefault()} onclick={clearBrand}><Icon name="x" /></button>
					{/if}
				</div>
				{#if brandOpen && brandMatches.length}
					<div class="nc-bsug" role="listbox" aria-label="Saved brands">
						{#each brandMatches as b (b.id)}
							<button type="button" class="nc-bsug-it" role="option" aria-selected={false} onmousedown={(e) => e.preventDefault()} onclick={() => pickBrand(b.name)}>
								<span>{b.name}</span>
								<small>Saved</small>
							</button>
						{/each}
					</div>
				{/if}
				<small class="nc-hint">{name.trim() ? (known ? 'A brand you know: their details are filled in' : 'New brand: their Instagram is saved too') : 'Who is the content for?'}</small>
				{#if agency || agencyOpen}
					<label for="nc-agency" class="nc-lbl">Sent by an agency</label>
					<input class="nc-brand nc-agency" id="nc-agency" placeholder="Agency name" autocomplete="off" bind:value={agency} oninput={() => (agencyTouched = true)} />
					<small class="nc-hint">{agencyRead && agency === agencyRead ? 'Read from their message. ' : ''}The brand is who the content is for; the agency stays on the collab as who you deal with.</small>
				{:else}
					<button type="button" class="nc-link nc-agency-add" onclick={() => (agencyOpen = true)}>+ Sent by an agency for this brand?</button>
				{/if}
			{:else if step === 'deal'}
				<div class="nc-head"><span class="nc-eb">{name}</span><h2 id="nc-title" class="nc-h">The deal</h2></div>
				<div class="nc-group">
					<span class="nc-eb">How they pay</span>
					<div class="nc-seg" role="group" aria-label="How they pay">
						{#each Object.entries(TYPE_LABEL) as [v, l] (v)}<button type="button" class:on={f.type === v} aria-pressed={f.type === v} onclick={() => (f.type = v as CollabType)}>{l}</button>{/each}
					</div>
				</div>
				<div class="nc-group">
					<span class="nc-eb">What you'll make</span>
					<div class="nc-steps">
						{#each f.deliv as d (d.kind)}
							<div class="nc-step">
								<span>{d.kind}</span>
								<button type="button" class="nc-sb" aria-label="One less {d.kind}" onclick={() => qty(d.kind, -1)} disabled={d.qty === 0}>−</button>
								<b>{d.qty}</b>
								<button type="button" class="nc-sb" aria-label="One more {d.kind}" onclick={() => qty(d.kind, 1)}>+</button>
							</div>
						{/each}
						{#if more.length}<div class="nc-step nc-more-k">{#each more as k (k)}<button type="button" class="nc-chip" onclick={() => !f.deliv.some((d) => d.kind === k) && f.deliv.push({ kind: k, qty: 1 })}>+ {k}</button>{/each}</div>{/if}
					</div>
				</div>
				{#if paidPart}
					<div class="nc-group">
						<label for="nc-fee" class="nc-eb">Your fee</label>
						<div class="nc-money"><span>₹</span><input id="nc-fee" type="number" inputmode="numeric" min="0" placeholder="0" value={f.fee || ''} oninput={(e) => (f.fee = Number((e.currentTarget as HTMLInputElement).value) || 0)} />{#if parsed?.fee && f.fee === parsed.fee}<small>their offer</small>{/if}</div>
					</div>
					{#if rateCard > 0 && rateCard !== f.fee}
						<div class="nc-rate">
							<span><b>Your rates say {inr(rateCard)}</b><small>for {delivText(f.deliv.filter((d) => d.qty > 0))}, from your rate card</small></span>
							<button type="button" class="nc-ghost" onclick={() => (f.fee = rateCard)}>Use {inr(rateCard)}</button>
						</div>
					{/if}
				{/if}
				{#if productPart}
					<div class="nc-group">
						<!-- A stay, a meal or an event is never shipped: nothing to wait for, she marks it done once she's had it. -->
						<span class="nc-eb">What they give</span>
						<div class="nc-chips" role="group" aria-label="What they give">
							<button type="button" class="nc-opt" class:on={f.kind === 'product'} aria-pressed={f.kind === 'product'} onclick={() => ((f.kind = 'product'), (kindTapped = true))}>A product (shipped)</button>
							<button type="button" class="nc-opt" class:on={f.kind === 'experience'} aria-pressed={f.kind === 'experience'} onclick={() => ((f.kind = 'experience'), (kindTapped = true))}>An experience</button>
						</div>
						<input id="nc-prod" class="nc-in" aria-label={f.kind === 'experience' ? 'The experience' : 'The product'} placeholder={f.kind === 'experience' ? 'e.g. 1-night stay, dinner for two' : 'e.g. Skincare kit'} bind:value={f.product} oninput={() => !kindTapped && (f.kind = EXP.test(f.product) ? 'experience' : 'product')} />
						<div class="nc-money sm"><span>₹</span><input type="number" inputmode="numeric" min="0" placeholder="Its value" aria-label="Its value" value={f.productValue || ''} oninput={(e) => (f.productValue = Number((e.currentTarget as HTMLInputElement).value) || 0)} /></div>
					</div>
				{/if}
				<div class="nc-group">
					<label for="nc-usage" class="nc-eb">Usage rights</label>
					<Select id="nc-usage" bind:value={f.usage} options={USAGE.map((u) => ({ value: u, label: usageOption(u) }))} />
				</div>
			{:else}
				<div class="nc-head"><span class="nc-eb">{name}</span><h2 id="nc-title" class="nc-h">{f.someday ? 'Someday, no date yet' : 'When it goes live'}</h2></div>
				<div class="nc-group" hidden={f.someday}>
					<span class="nc-eb">Go-live date</span>
					<div class="nc-chips" role="group" aria-label="Go-live date">
						{#each liveChoices as o (o.d)}<button type="button" class="nc-opt" class:on={f.live === o.d && !pickLive} aria-pressed={f.live === o.d} onclick={() => ((pickLive = false), setLive(o.d))}>{o.l}</button>{/each}
						<button type="button" class="nc-opt" class:on={pickLive} onclick={() => (pickLive = true)}>{pickLive && f.live ? day(f.live) : 'Pick a date'}</button>
					</div>
					{#if pickLive}<DatePicker ariaLabel="Go-live date" value={f.live} min={todayIso()} onchange={(v) => setLive(v || '')} />{/if}
					{#if f.live}
						<p class="nc-hint">Draft to the brand by <b>{day(f.draft)}</b>{draftTouched ? '' : ', three days before'}. <button type="button" class="nc-link" onclick={() => (pickDraft = !pickDraft)}>Change</button></p>
						{#if pickDraft}<DatePicker ariaLabel="Draft due" value={f.draft} min={todayIso()} onchange={(v) => ((f.draft = v || ''), (draftTouched = true))} />{/if}
					{/if}
				</div>
				<div class="nc-group">
					<span class="nc-eb">Where it stands</span>
					<div class="nc-seg" role="group" aria-label="Where it stands">
						<button type="button" class:on={!f.agreed && !f.someday} aria-pressed={!f.agreed && !f.someday} onclick={() => ((f.agreed = false), (f.someday = false))}>Still talking</button>
						<button type="button" class:on={f.agreed && !f.someday} aria-pressed={f.agreed && !f.someday} onclick={() => ((f.agreed = true), (f.someday = false))}>Agreed</button>
						<button type="button" class:on={f.someday} aria-pressed={f.someday} onclick={() => ((f.agreed = false), (f.someday = true))}>Someday</button>
					</div>
					{#if f.someday}<p class="nc-hint">A brand said “later”, with no date. It goes on your Someday list, out of Today and your reminders, until you bring it back.</p>{/if}
				</div>
				<div class="nc-ticket">
					<div class="nc-band">
						<span class="nc-tile" aria-hidden="true">{name.trim().charAt(0).toUpperCase()}</span>
						<span class="nc-tw"><b>{name}</b><small>{agency.trim() ? `via ${agency.trim()} · ` : ''}{delivText(f.deliv.filter((d) => d.qty > 0)) || 'Content to agree'}</small></span>
						{#if paidPart && f.fee}<b class="nc-tm">{inr(f.fee)}</b>{/if}
					</div>
					<div class="nc-cut" aria-hidden="true"></div>
					<div class="nc-tf"><span>{TYPE_LABEL[f.type]} · {usageOption(f.usage)}</span><b>{f.live ? `Live ${day(f.live)}` : 'No date yet'}</b></div>
				</div>
				{#if fromIg && (!many || which >= reads.length - 1)}
					<label class="nc-reply">
						<input type="checkbox" bind:checked={reply} />
						<span><b>Reply on Instagram</b>{#if reply}<textarea rows="3" bind:value={replyText} oninput={() => (replyTouched = true)} aria-label="Your reply"></textarea>{:else}<small>Send them a quick yes as you add it</small>{/if}</span>
					</label>
				{/if}
			{/if}
		</div>

		<footer class="nc-foot">
			<button type="button" class="nc-go" disabled={busy || !canNext} onclick={next}>
				{#if busy}<span class="spinner"></span>{/if}
				{step === 'paste' ? 'Next' : step === 'ask' ? 'Looks right · Next' : step === 'deal' ? 'Next: dates' : many && which < reads.length - 1 ? `Add & next: ${reads[which + 1]?.brand || 'collab ' + (which + 2)}` : many ? `Add the last one` : 'Add collab'}
				{#if !busy && step !== 'when'}<Icon name="arrow" />{/if}
			</button>
			{#if step === 'ask'}<button type="button" class="nc-text" onclick={notCollab}>{fromIg ? 'Not a collab' : 'Cancel'}</button>{/if}
			{#if step === 'paste' && !brandOpen}
				<p class="nc-more">Adding many? <a href="/studio/import" onclick={close}>Import</a> · Ambassador? <a href="/studio/brands" onclick={close}>Monthly deal</a></p>
			{/if}
		</footer>
	</div>
</div>

<style>
	/* One sheet that fits any screen: the header and the button stay put, the middle scrolls (no scroll bar). */
	:global([data-side]) .dialog.nc { display: flex; flex-direction: column; width: min(480px, 100%); height: min(880px, calc(100dvh - 32px)); max-height: calc(100dvh - 32px); padding: 0; overflow: hidden; border: 1px solid var(--line); border-radius: 26px; background: radial-gradient(130% 30% at 50% 0%, color-mix(in oklab, var(--g1) 14%, transparent), transparent 72%), var(--surface); box-shadow: var(--shadow-lg); }
	@media (max-width: 760px) {
		/* Lock scrim to top of viewport and size cleanly to visualViewport without transform/scroll oscillation. */
		:global([data-side]) .dialog-scrim.nc-scrim {
			position: fixed;
			inset: 0;
			top: var(--vv-top, 0px) !important;
			bottom: auto !important;
			height: var(--vv-h, 100dvh) !important;
			padding: 0 !important;
			overflow: hidden;
			overscroll-behavior: none;
			animation: none !important;
			transition: none !important;
		}
		:global([data-side]) .nc-scrim > .dialog.nc {
			border: 0 !important;
			border-radius: 0 !important;
			height: 100% !important;
			max-height: 100% !important;
			box-shadow: none !important;
			width: 100%;
			height: 100%;
			max-height: 100%;
			padding: 8px 0 0 !important;
			border-radius: 24px 24px 0 0;
			border-width: 1px 0 0;
			animation: none !important;
			transition: none !important;
		}
		.nc-top { padding: 6px 10px 2px 14px; }
		.nc-body { gap: 10px; padding: 4px 18px 12px; scroll-behavior: auto; }
		:global([data-side]) .nc .nc-h { font-size: clamp(26px, 7.5vw, 31px); line-height: 1.05; }
		:global([data-side]) .nc .nc-sub { margin: -4px 0 0; font-size: 13px; line-height: 1.35; }
		.nc-pill { height: 46px; gap: 3px; }
		.nc-pill :global(.ic) { width: 18px; height: 18px; }
		.nc-lbl { margin-bottom: -6px; }
		.nc-brand { height: 44px; font-size: 23px; }
		.nc-more { font-size: 12px; line-height: 1.4; }
		.nc-foot { padding: 10px 18px calc(12px + env(safe-area-inset-bottom, 0px)); }
		.nc-go { height: 48px; }
	}
	.nc-top { position: relative; z-index: 2; display: flex; flex: none; align-items: center; gap: 10px; padding: 10px 10px 8px 14px; background: var(--surface); border-bottom: 1px solid var(--line); }
	.nc-ib { width: 44px; height: 44px; flex: none; display: grid; place-items: center; border: 0; background: none; color: var(--ink-2); cursor: pointer; }
	.nc-ib :global(.ic) { width: 20px; height: 20px; }
	.nc-prog { flex: 1; display: flex; gap: 6px; }
	.nc-prog i { height: 4px; flex: 1; background: var(--line-strong); transition: background .3s; }
	.nc-prog i.done { background: var(--g1); }
	.nc-prog i.on { background: var(--ink); }
	.nc-eb { font-size: 10.5px; font-weight: 800; letter-spacing: .17em; text-transform: uppercase; color: var(--ink-3); }
	.nc-grow { flex: 1; padding-left: 6px; }
	.nc-body { flex: 1; min-height: 0; overflow-y: auto; overflow-anchor: none; overscroll-behavior: contain; scroll-padding-top: 16px; scrollbar-width: none; display: flex; flex-direction: column; gap: 14px; padding: 14px 20px 18px; }
	.nc-body > * { flex-shrink: 0; }
	.nc-body::-webkit-scrollbar { display: none; }
	.nc-head { display: flex; flex-direction: column; gap: 6px; }
	:global([data-side]) .nc .nc-h { margin: 0; font: 400 clamp(30px, 9vw, 38px)/1.04 var(--f-serif, Georgia, serif); letter-spacing: -.01em; overflow-wrap: anywhere; }
	.nc-grad { font-style: italic; padding-right: 4px; background: linear-gradient(90deg, var(--g1), var(--g2) 60%, var(--g3)); -webkit-background-clip: text; background-clip: text; color: transparent; }
	:global([data-side]) .nc .nc-sub { margin: -6px 0 0; font-size: 14.5px; color: var(--ink-3); }
	.nc-compose { display: flex; flex-direction: column; background: var(--bg); border: 1px solid var(--line-strong); box-shadow: 4px 4px 0 var(--line-strong); }
	.nc-compose:focus-within { border-color: var(--ink); box-shadow: 4px 4px 0 var(--accent); }
	.nc-compose textarea { display: block; flex: none; width: 100%; height: 240px; min-height: 240px; box-sizing: border-box; border: 0; outline: 0; resize: none; overflow-y: auto; overscroll-behavior: contain; background: none; color: var(--ink); font: 400 16px/1.5 var(--f-body, inherit); padding: 14px 16px 8px; scrollbar-width: none; }
	.nc-compose textarea::-webkit-scrollbar { display: none; }
	.nc-tools { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); border-top: 1px dashed var(--line-strong); }
	.nc-pill { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 5px; height: 60px; border: 0; background: transparent; color: var(--ink-2); font: 700 10px var(--f-body, inherit); letter-spacing: .1em; text-transform: uppercase; cursor: pointer; }
	.nc-pill + .nc-pill { border-left: 1px dashed var(--line-strong); }
	.nc-pill :global(.ic) { width: 21px; height: 21px; color: var(--ink); }
	.nc-pill.ai :global(.ic) { color: var(--g2); }
	.nc-pill.rec { background: color-mix(in oklab, var(--g2) 12%, transparent); }
	.nc-pill:disabled { opacity: .5; }
	.nc-note { display: flex; align-items: center; gap: 8px; margin: 0; font-size: 14px; color: var(--ink-2); }
	.nc-lbl { margin-bottom: -10px; font-size: 10.5px; font-weight: 800; letter-spacing: .17em; text-transform: uppercase; color: var(--ink-3); }
	.nc-bwrap { position: relative; display: flex; align-items: center; }
	.nc-brand { width: 100%; height: 52px; box-sizing: border-box; padding: 0 36px 0 2px; border: 0; border-bottom: 2px solid var(--line-strong); outline: 0; border-radius: 0; background: transparent; color: var(--ink); font: 400 28px var(--f-serif, Georgia, serif); }
	.nc-brand:focus { border-bottom-color: var(--ink); }
	.nc-bclear { position: absolute; right: 0; width: 32px; height: 32px; display: grid; place-items: center; border: 0; border-radius: 50%; background: var(--surface-2); color: var(--ink-2); cursor: pointer; }
	.nc-bclear :global(.ic) { width: 14px; height: 14px; }
	.nc-bsug { display: flex; flex-direction: column; border-radius: 14px; border: 1px solid var(--line-strong); background: var(--bg); overflow: hidden; margin-top: -6px; }
	.nc-bsug-it { display: flex; align-items: center; justify-content: space-between; gap: 10px; width: 100%; padding: 11px 14px; border: 0; border-top: 1px solid var(--line); background: transparent; color: var(--ink); font: 500 14.5px var(--f-body, inherit); text-align: left; cursor: pointer; }
	.nc-bsug-it:first-child { border-top: 0; }
	.nc-bsug-it:active, .nc-bsug-it:hover { background: var(--surface-2); }
	.nc-bsug-it small { font-size: 11px; font-weight: 600; color: var(--g1); text-transform: uppercase; letter-spacing: .08em; }
	.nc-more { margin: 8px 0 0; text-align: center; font-size: 12.5px; color: var(--ink-3); line-height: 1.4; }
	.nc-more a { color: var(--ink-2); font-weight: 600; }
	.nc-from { display: flex; align-items: center; gap: 12px; }
	.nc-av { width: 40px; height: 40px; flex: none; display: grid; place-items: center; background: var(--g1); color: #fff; font-weight: 800; }
	.nc-who { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
	.nc-who b { font-size: 14.5px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
	.nc-who small { font-size: 12.5px; color: var(--ink-3); }
	.nc-link { min-height: 44px; padding: 0 4px; border: 0; background: none; color: var(--accent); font: 700 13.5px var(--f-body, inherit); cursor: pointer; }
	.nc-hint .nc-link { min-height: 0; padding: 0; }
	.nc-chat { margin: 0; max-height: 180px; overflow-y: auto; scrollbar-width: none; padding: 12px 14px; background: var(--bg); border: 1px solid var(--line); font: 400 13.5px/1.5 var(--f-body, inherit); color: var(--ink-2); white-space: pre-wrap; overflow-wrap: anywhere; }
	.nc-card { border: 1px solid var(--line-strong); background: var(--bg); box-shadow: 4px 4px 0 var(--line-strong); }
	.nc-card-h { display: flex; align-items: center; gap: 8px; min-height: 44px; padding: 0 14px; border-bottom: 1px solid var(--line-strong); }
	.nc-card-h :global(.ic) { width: 16px; height: 16px; color: var(--g2); }
	.nc-card-h .nc-eb { color: var(--ink); }
	.nc-reading { margin-left: auto; font-size: 12.5px; }
	.nc-line { display: flex; align-items: center; gap: 12px; width: 100%; min-height: 50px; padding: 4px 14px; border: 0; border-top: 1px dashed var(--line-strong); background: none; color: var(--ink); text-align: left; cursor: pointer; font: inherit; }
	.nc-line:first-of-type { border-top: 0; }
	.nc-line:active { background: var(--surface-2); }
	.nc-k { width: 104px; flex: none; font-size: 13px; color: var(--ink-3); }
	.nc-v { flex: 1; min-width: 0; font-size: 15px; font-weight: 600; overflow-wrap: anywhere; }
	.nc-v.money { font: 400 21px var(--f-serif, Georgia, serif); }
	.nc-v.miss { font-weight: 500; color: var(--warn, #c77a1e); }
	.nc-ok { display: grid; color: var(--ok); }
	.nc-ok :global(.ic) { width: 17px; height: 17px; }
	.nc-add { font-size: 11.5px; font-weight: 800; letter-spacing: .08em; text-transform: uppercase; color: var(--accent); }
	.nc-hint { margin: 0; font-size: 13px; line-height: 1.5; color: var(--ink-3); }
	.nc-hint b { color: var(--ink); }
	small.nc-hint { margin-top: -8px; }
	.nc-group { display: flex; flex-direction: column; gap: 10px; }
	.nc-seg { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); gap: 8px; }
	.nc-seg button, .nc-opt { min-height: 46px; padding: 0 10px; border: 1px solid var(--line-strong); background: transparent; color: var(--ink-2); font: 700 13.5px var(--f-body, inherit); cursor: pointer; transition: transform .07s, box-shadow .07s; }
	.nc-seg button.on, .nc-opt.on { background: var(--ink); color: var(--bg); border-color: var(--ink); box-shadow: 3px 3px 0 var(--g1); }
	.nc-chips { display: flex; flex-wrap: wrap; gap: 8px; }
	.nc-steps { border: 1px solid var(--line-strong); background: var(--bg); }
	.nc-step { display: flex; align-items: center; gap: 10px; min-height: 56px; padding: 4px 6px 4px 16px; border-top: 1px dashed var(--line-strong); }
	.nc-step:first-child { border-top: 0; }
	.nc-step > span { flex: 1; font-size: 16px; font-weight: 600; }
	.nc-step > b { width: 28px; text-align: center; font: 400 26px var(--f-serif, Georgia, serif); }
	.nc-sb { width: 44px; height: 44px; display: grid; place-items: center; border: 1px solid var(--line-strong); background: var(--surface); color: var(--ink); font-size: 20px; cursor: pointer; }
	.nc-sb:disabled { opacity: .35; }
	.nc-more-k { flex-wrap: wrap; gap: 8px; padding: 10px 12px; }
	.nc-chip { min-height: 36px; padding: 0 12px; border: 1px solid var(--line-strong); border-radius: 999px; background: transparent; color: var(--ink-2); font: 600 13px var(--f-body, inherit); cursor: pointer; }
	.nc-money { display: flex; align-items: baseline; gap: 6px; border-bottom: 2px solid var(--ink); }
	.nc-money span { font: 400 28px var(--f-serif, Georgia, serif); color: var(--ink-3); }
	.nc-money input { flex: 1; min-width: 0; height: 54px; border: 0; outline: 0; background: transparent; color: var(--ink); font: 400 38px var(--f-serif, Georgia, serif); padding: 0; }
	.nc-money small { font-size: 12.5px; color: var(--ink-3); white-space: nowrap; }
	.nc-money.sm { border-bottom-width: 1px; border-color: var(--line-strong); }
	.nc-money.sm input { height: 44px; font-size: 24px; }
	.nc-money.sm span { font-size: 20px; }
	.nc-in { height: 48px; padding: 0 14px; border: 1px solid var(--line-strong); background: var(--bg); color: var(--ink); font: 400 16px var(--f-body, inherit); outline: 0; }
	.nc-in:focus { border-color: var(--ink); }
	.nc-rate { display: flex; align-items: center; gap: 12px; padding: 12px 14px; border: 1px solid color-mix(in oklab, var(--g3) 50%, transparent); background: color-mix(in oklab, var(--g3) 9%, transparent); }
	.nc-rate > span { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px; }
	.nc-rate b { font-size: 14.5px; }
	.nc-rate small { font-size: 12.5px; line-height: 1.4; color: var(--ink-2); }
	.nc-ghost { min-height: 44px; padding: 0 12px; border: 1px solid var(--ink); background: transparent; color: var(--ink); font: 700 13px var(--f-body, inherit); white-space: nowrap; cursor: pointer; }
	.nc-ticket { border: 1px solid var(--line); border-radius: 18px; overflow: hidden; background: var(--bg); }
	.nc-band { display: flex; align-items: center; gap: 12px; padding: 14px 16px; background: linear-gradient(135deg, var(--g1), color-mix(in oklab, var(--g2) 70%, var(--g1))); color: #fff; }
	.nc-tile { width: 40px; height: 40px; flex: none; display: grid; place-items: center; border: 1px solid rgba(255, 255, 255, .4); border-radius: 10px; font-weight: 800; }
	.nc-tw { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
	.nc-tw b { font: italic 400 24px/1.05 var(--f-serif, Georgia, serif); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
	.nc-tw small { font-size: 10.5px; font-weight: 800; letter-spacing: .12em; text-transform: uppercase; opacity: .85; }
	.nc-tm { font-size: 19px; }
	.nc-cut { border-top: 2px dashed var(--line-strong); margin: 0 14px; }
	.nc-tf { display: flex; justify-content: space-between; gap: 10px; flex-wrap: wrap; padding: 12px 16px; font-size: 13.5px; }
	.nc-tf span { color: var(--ink-3); }
	.nc-reply { display: flex; align-items: flex-start; gap: 12px; padding: 14px; border: 1px solid var(--line-strong); cursor: pointer; }
	.nc-reply input { width: 20px; height: 20px; margin: 2px 0 0; flex: none; accent-color: var(--g1); }
	.nc-reply > span { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 6px; }
	.nc-reply b { font-size: 14.5px; }
	.nc-reply small { font-size: 13px; color: var(--ink-3); }
	.nc-reply textarea { width: 100%; box-sizing: border-box; resize: none; border: 1px solid var(--line); background: var(--bg); color: var(--ink); font: 400 14px/1.45 var(--f-body, inherit); padding: 8px 10px; outline: 0; scrollbar-width: none; }
	.nc-foot { display: flex; flex: none; flex-direction: column; gap: 4px; padding: 12px 20px calc(16px + env(safe-area-inset-bottom, 0px)); border-top: 1px solid var(--line); background: var(--surface); }
	.nc-go { display: flex; align-items: center; justify-content: center; gap: 10px; height: 54px; border: 0; background: var(--ink); color: var(--bg); font: 800 16px var(--f-body, inherit); box-shadow: 4px 4px 0 var(--g2); cursor: pointer; transition: transform .07s, box-shadow .07s, opacity .2s; }
	.nc-go:not(:disabled):active { transform: translate(4px, 4px); box-shadow: 0 0 0 var(--g2); }
	.nc-go:disabled { background: var(--surface-2); color: var(--ink-3); border: 1px solid var(--line); box-shadow: none; opacity: 1; cursor: default; }
	.nc-go :global(.ic) { width: 18px; height: 18px; }
	.nc-multi { display: flex; flex-direction: column; gap: 10px; padding: 14px; border: 1px solid color-mix(in oklab, var(--g1) 45%, transparent); background: color-mix(in oklab, var(--g1) 8%, transparent); }
	.nc-multi p { margin: 0; font-size: 14px; line-height: 1.45; color: var(--ink-2); }
	.nc-multi b { color: var(--ink); }
	.nc-opt.sm { display: inline-flex; align-items: center; gap: 6px; min-height: 36px; font-size: 13px; cursor: default; }
	.nc-opt.sm :global(.ic) { width: 14px; height: 14px; }
	.nc-opt.done { color: var(--ok); border-color: color-mix(in oklab, var(--ok) 45%, transparent); }
	.nc-agency { font-size: 22px; height: 46px; }
	.nc-agency-add { align-self: flex-start; margin-top: -6px; }
	.nc-text { height: 44px; border: 0; background: none; color: var(--ink-2); font: 600 14px var(--f-body, inherit); cursor: pointer; }
	/* Short screens (iPhone SE, a laptop window made small): tighter, so most of a step fits at once. */
	@media (max-height: 700px) {
		.nc-body { gap: 12px; }
		:global([data-side]) .nc .nc-h { font-size: 30px; }
		.nc-line { min-height: 44px; }
		.nc-step { min-height: 50px; }
		.nc-go { height: 50px; }
	}
	.nc-quick { display: flex; flex-direction: column; gap: 8px; margin-top: 2px; }
	.nc-qlbl { font-size: 10px; font-weight: 800; letter-spacing: .16em; text-transform: uppercase; color: var(--ink-3); }
	.nc-qchips { display: flex; flex-wrap: wrap; gap: 7px; }
	.nc-qchip { padding: 7px 12px; border-radius: 999px; border: 1px solid var(--line-strong); background: var(--surface-2); color: var(--ink-2); font: 600 12.5px var(--f-body, inherit); cursor: pointer; }
	.nc-qchip:active, .nc-qchip:hover { border-color: var(--g1); color: var(--ink); }
	@media (max-width: 760px) {
		.nc-top { padding-top: calc(10px + env(safe-area-inset-top, 0px)); }
		.nc-compose textarea { height: 180px; min-height: 180px; padding: 14px 16px 8px; font-size: 16px; line-height: 1.48; }
	}
	@media (max-width: 760px) and (max-height: 620px) {
		.nc-compose textarea { height: 104px; min-height: 104px; padding: 10px 14px 6px; }
	}
	@media (prefers-reduced-motion: reduce) {
		.nc-go, .nc-seg button, .nc-opt { transition: none; }
	}
</style>
