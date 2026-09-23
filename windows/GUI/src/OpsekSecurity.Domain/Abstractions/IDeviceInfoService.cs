using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Domain.Abstractions;

public interface IDeviceInfoService
{
    DeviceInfo Current { get; }
}
