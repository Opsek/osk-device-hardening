using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

public interface IDeviceInfoService
{
    DeviceInfo Current { get; }
}
