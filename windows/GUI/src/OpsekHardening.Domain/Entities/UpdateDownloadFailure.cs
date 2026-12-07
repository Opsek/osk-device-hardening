namespace OpsekHardening.Domain.Entities;

/// <summary>Why a release installer was not handed to the user.
/// VerificationNotConfigured and UnsignedRelease mean the release cannot be
/// verified at all. BadSignature, AssetNotListed and ChecksumMismatch mean
/// verification ran and failed.</summary>
public enum UpdateDownloadFailure
{
    /// <summary>This build has no pinned release signing key.</summary>
    VerificationNotConfigured,

    /// <summary>The release has no installer, no SHA256SUMS or no SHA256SUMS.sig.</summary>
    UnsignedRelease,

    /// <summary>SHA256SUMS.sig does not verify against the pinned key.</summary>
    BadSignature,

    /// <summary>The signed checksums do not list the installer.</summary>
    AssetNotListed,

    /// <summary>The downloaded installer does not match its signed checksum.</summary>
    ChecksumMismatch,

    Network,
    FileSystem,
}

public sealed class UpdateDownloadException(UpdateDownloadFailure failure, string? detail = null)
    : Exception(detail is null ? failure.ToString() : $"{failure}: {detail}")
{
    public UpdateDownloadFailure Failure { get; } = failure;

    public string? Detail { get; } = detail;

    /// <summary>True when the app blocked the release: verification failed (a
    /// tampered release) or was impossible because the release has no signed
    /// installer for this machine. Either way nothing is offered instead.</summary>
    public bool IsTamperSignal => Failure is UpdateDownloadFailure.UnsignedRelease
        or UpdateDownloadFailure.BadSignature
        or UpdateDownloadFailure.AssetNotListed
        or UpdateDownloadFailure.ChecksumMismatch;
}
