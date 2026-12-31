namespace P4sc4l.Core;

// Host must serialize calls on one game thread. One service is shared by both protagonists.
public sealed class AssignmentService
{
    private readonly Settings settings;
    private readonly Dialogue dialogue;
    private readonly IGameAdapter game;
    private readonly IStateStore store;
    private readonly IRandomSource random;
    private State state;
    private Offer? quote;
    private string? selectedCategory;
    private bool registered;

    public AssignmentService(Settings settings, Dialogue dialogue, IGameAdapter game,
        IStateStore store, IRandomSource random)
    {
        settings.Validate();
        this.settings = settings;
        this.dialogue = dialogue;
        this.game = game;
        this.store = store;
        this.random = random;
        state = store.Load();
        if (state.Phase == Phase.Quoted || !Enum.IsDefined(state.Phase) ||
            (state.Phase is Phase.Available or Phase.Cooldown ? state.Job is not null : state.Job is null))
            throw new InvalidDataException("Invalid assignment save.");
        Tick();
    }

    public Phase Status => quote is not null ? Phase.Quoted : state.Phase;
    public bool Unlocked => settings.UnlockMode == "Immediate" || game.IsMissionUnlocked;

    public void Contact(Character character, ContactChannel channel)
    {
        Tick();
        if (!Unlocked) return;
        if (state.Phase != Phase.Available)
        {
            game.ShowDialogue(character, state.Phase == Phase.Cooldown ? dialogue.Cooldown : dialogue.Busy);
            return;
        }
        // A new call/text starts a fresh unpaid selection; no money changes hands.
        quote = null;
        selectedCategory = null;
        game.ShowDialogue(character, dialogue.Greeting);
        game.ShowCategories(character, settings.EligibleCategories);
    }

    public IReadOnlyList<Location> SelectCategory(Character character, string category)
    {
        Tick();
        if (!Unlocked || state.Phase != Phase.Available || !settings.EligibleCategories.Contains(category))
            return Array.Empty<Location>();
        selectedCategory = category;
        quote = null;
        var markers = game.Locations.Where(x => x.Category == category).ToArray();
        game.ShowMap(character, markers);
        return markers;
    }

    public Offer? SelectLocation(Character character, string id)
    {
        Tick();
        if (!Unlocked || state.Phase != Phase.Available || selectedCategory is null ||
            !game.Locations.Any(x => x.Id == id && x.Category == selectedCategory &&
                settings.EligibleCategories.Contains(x.Category))) return null;
        quote = new Offer(Guid.NewGuid(), id, random.Inclusive(settings.MinFee, settings.MaxFee));
        game.ShowDialogue(character, dialogue.FormatQuote(quote.Fee, settings.Currency));
        return quote;
    }

    public bool Decline(Character character, Guid offerId)
    {
        if (quote?.Id != offerId || state.Phase != Phase.Available) return false;
        quote = null;
        selectedCategory = null;
        game.ShowDialogue(character, dialogue.Declined);
        return true;
    }

    public bool Accept(Character character, Guid offerId)
    {
        Tick();
        if (!Unlocked || state.Phase != Phase.Available || quote is not { } current ||
            current.Id != offerId) return false;
        var assignment = new Assignment(current.Id, current.LocationId, current.Fee,
            random.Inclusive(settings.MinPreparationGameMinutes, settings.MaxPreparationGameMinutes),
            random.Inclusive(settings.MinDelayRealSeconds, settings.MaxDelayRealSeconds));
        // Persist intent before charging. A retry uses the same transaction ID.
        Set(new State { Phase = Phase.PaymentPending, Job = assignment,
            Deadline = checked(game.Clock.GameMinutes + assignment.PreparationMinutes) });
        quote = null;
        selectedCategory = null;
        var success = FinishPayment();
        game.ShowDialogue(character, success ? dialogue.Accepted : dialogue.InsufficientFunds);
        return success;
    }

    private bool FinishPayment()
    {
        var job = state.Job!;
        if (game.TryCharge(job.Id, job.Fee) != ChargeResult.Paid)
        {
            Set(new State());
            return false;
        }
        Set(state with { Phase = Phase.Preparing });
        return true;
    }

    public void Tick()
    {
        if (Unlocked && !registered)
        {
            game.RegisterContact(settings.ContactName);
            registered = true;
        }
        if (state.Phase == Phase.PaymentPending) FinishPayment();
        var now = game.Clock;
        if (state.Phase == Phase.Preparing && now.GameMinutes >= state.Deadline)
            Set(state with { Phase = Phase.Armed, ReadyMessagePending = true, Deadline = 0 });
        if (state.ReadyMessagePending)
        {
            game.SendTextOnce(state.Job!.Id, settings.ContactName, dialogue.Ready);
            Set(state with { ReadyMessagePending = false });
        }
        if (state.Phase == Phase.EffectActive && now.RealSeconds >= state.Deadline)
        {
            Set(new State { Phase = Phase.Cooldown,
                Deadline = checked(now.GameMinutes + settings.CooldownGameMinutes) });
        }
        if (state.Phase == Phase.Cooldown && now.GameMinutes >= state.Deadline)
            Set(new State());
    }

    // Called only for a fictional in-game alarm request. Return extra seconds, never alter police AI.
    // Stable event IDs allow the host to retry the same request without consuming another assignment.
    public int OnAlarmRequested(string locationId, Guid eventId)
    {
        Tick();
        if (state.Phase == Phase.EffectActive && state.AlarmEventId == eventId && state.Job!.LocationId == locationId)
            return (int)Math.Max(0, state.Deadline - game.Clock.RealSeconds);
        if (state.Phase != Phase.Armed || state.Job!.LocationId != locationId) return 0;
        var seconds = state.Job.DelaySeconds;
        Set(state with { Phase = Phase.EffectActive, AlarmEventId = eventId,
            Deadline = checked(game.Clock.RealSeconds + seconds) });
        return seconds;
    }

    // No cancel/refund operation exists after acceptance.
    private void Set(State next)
    {
        store.Save(next);
        state = next;
    }
}
