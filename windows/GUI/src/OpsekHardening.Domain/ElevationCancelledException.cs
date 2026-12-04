namespace OpsekHardening.Domain;

/// <summary>
/// The user dismissed the UAC prompt. Surfaced as a calm banner, never as
/// an error dialog: declining elevation is a legitimate choice.
/// </summary>
public sealed class ElevationCancelledException : Exception
{
    public ElevationCancelledException()
        : base("The administrator prompt was cancelled.")
    {
    }
}
