using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using OBMS.WebAPI.Models;
using OBMS.WebAPI.Repositories.Implementation;
using OBMS.WebAPI.Repositories.Interface;
using OBMS.WebAPI.BusinessObjects;
using OBMS.WebAPI.Hubs;
using System.Text;

// Fix: synchronous EF Core calls on ASP.NET Core thread pool can cause
// thread starvation / deadlock.  Raise the minimum worker + IO thread count
// so the pool always has threads available for DB-bound synchronous work.
System.Threading.ThreadPool.SetMinThreads(50, 50);

var builder = WebApplication.CreateBuilder(args);

// Environment Configuration
var environment = builder.Environment;

builder.Configuration
    .AddJsonFile($"appsettings.{environment.EnvironmentName}.json",
        optional: true,
        reloadOnChange: true);

// JWT Key
var key = Encoding.ASCII.GetBytes("obms-authentication");

// Database Connection
builder.Services.AddDbContext<OBMSDbContext>(options =>
    options.UseSqlServer(
        builder.Configuration.GetConnectionString("obms"),
        sqlOptions => {
            sqlOptions.CommandTimeout(15);         // 15s max per query - prevents infinite hang
            sqlOptions.EnableRetryOnFailure(
                maxRetryCount: 2,                  // only 2 retries (not unlimited)
                maxRetryDelay: TimeSpan.FromSeconds(3),
                errorNumbersToAdd: null
            );
        }
    ));

// Controllers
builder.Services.AddControllers(options =>
{
    options.SuppressImplicitRequiredAttributeForNonNullableReferenceTypes = true;
});

builder.Services.AddMvc().AddJsonOptions(options =>
{
    options.JsonSerializerOptions.PropertyNamingPolicy = null;
});

// Swagger
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// Dependency Injection
builder.Services.AddScoped<IRegisterRepository, RegisterRepository>();
builder.Services.AddScoped<IMasterRepository, MasterRepository>();
builder.Services.AddScoped<IEmployeeRepository, EmployeeRepository>();
builder.Services.AddScoped<IPayrollRepository, PayrollRepository>();
builder.Services.AddScoped<IAgreementRepository, AgreementRepository>();
// Part 7: Notification + Approval must be registered before InventoryRepository
// because InventoryRepository optionally depends on them.
builder.Services.AddScoped<INotificationRepository, NotificationRepository>();
builder.Services.AddScoped<IApprovalRepository, ApprovalRepository>();
builder.Services.AddScoped<IInventoryRepository, InventoryRepository>();
builder.Services.AddScoped<IFinanceRepository, FinanceRepository>();
builder.Services.AddScoped<ISalaryProcess, SalaryProcess>();
builder.Services.AddScoped<IAccountingRepository, AccountingRepository>();
builder.Services.AddScoped<ICreditDebitNoteRepository, CreditDebitNoteRepository>();

// JWT Authentication
// SignalR sends the token as a query-string parameter (?access_token=...)
// because WebSockets cannot set Authorization headers.
// We read it from the query string and forward it as the bearer token.
builder.Services.AddAuthentication(options =>
{
    options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
    options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
})
.AddJwtBearer(options =>
{
    options.TokenValidationParameters = new TokenValidationParameters
    {
        ValidateIssuer = true,
        ValidateAudience = true,
        ValidateLifetime = true,
        ValidateIssuerSigningKey = true,
        ValidIssuer = "yourapi.com",
        ValidAudience = "yourapi.com",
        IssuerSigningKey = new SymmetricSecurityKey(key),
        ClockSkew = TimeSpan.FromMinutes(5)
    };

    // Allow the token to come from the query string for SignalR WebSocket connections
    options.Events = new JwtBearerEvents
    {
        OnMessageReceived = context =>
        {
            var accessToken = context.Request.Query["access_token"];
            var path = context.HttpContext.Request.Path;

            // Only apply the query-string token to the SignalR hub endpoint
            if (!string.IsNullOrEmpty(accessToken) &&
                path.StartsWithSegments("/hubs/notifications"))
            {
                context.Token = accessToken;
            }
            return Task.CompletedTask;
        }
    };
});

// SignalR - real-time notification delivery
builder.Services.AddSignalR();

var app = builder.Build();

// Swagger - ALL Environments
app.UseSwagger();
app.UseSwaggerUI();

// HTTPS redirect - disable if IIS site is HTTP-only
// app.UseHttpsRedirection();

// ROUTING - must come before CORS and Auth
app.UseRouting();

// CORS
// AllowAnyOrigin() cannot be used with AllowCredentials() (required for SignalR).
// So we explicitly list all known origins - local dev + live IIS server.
app.UseCors(policy =>
    policy.WithOrigins(
            "http://localhost:4200",           // Angular local dev (default)
            "http://localhost:4300",           // Angular local dev (alternate)
            "http://localhost:58557",          // Angular local dev (this session)
            "http://localhost:65015",          // Angular local dev (this session)
            "http://localhost:63859",          // Angular local dev (this session)
            "http://localhost:5002",           // API self / Swagger
            "http://124.217.236.37",           // Live server (bare port 80)
            "http://124.217.236.37:63388",     // FWG Live Angular app
            "http://124.217.236.37:63399",     // FWG Live API
            "http://124.217.236.37:64488",     // FWG UAT Angular app
            "http://124.217.236.37:64499",     // FWG UAT API
            "http://124.217.236.37:8008",      // FWG UAT Report server
            "http://124.217.236.37:8009",      // FWG Live Report server
            "http://124.217.236.37:8227",      // UAT Angular
            "http://124.217.236.37:8484",      // IND Angular
            "http://fwgobms.com:64488",        // OBMS Live Angular
            "http://fwgobms.com:64499",        // OBMS Live API
            "http://fwgobms.com"               // OBMS bare domain
          )
          .AllowAnyMethod()
          .AllowAnyHeader()
          .AllowCredentials());

// Authentication & Authorization
app.UseAuthentication();
app.UseAuthorization();

// Controllers
app.MapControllers();

// SignalR hub endpoint
app.MapHub<NotificationHub>("/hubs/notifications");

app.Run();
