SET NOCOUNT ON;
GO

IF DB_ID(N'Microsoft.eShopOnWeb.CatalogDb') IS NULL CREATE DATABASE [Microsoft.eShopOnWeb.CatalogDb];
GO
IF DB_ID(N'Microsoft.eShopOnWeb.Identity') IS NULL CREATE DATABASE [Microsoft.eShopOnWeb.Identity];
GO

USE [Microsoft.eShopOnWeb.CatalogDb];
GO
IF OBJECT_ID(N'[__EFMigrationsHistory]') IS NULL
BEGIN
    CREATE TABLE [__EFMigrationsHistory] (
        [MigrationId] nvarchar(150) NOT NULL,
        [ProductVersion] nvarchar(32) NOT NULL,
        CONSTRAINT [PK___EFMigrationsHistory] PRIMARY KEY ([MigrationId])
    );
END;
GO

BEGIN TRANSACTION;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE SEQUENCE [catalog_brand_hilo] START WITH 1 INCREMENT BY 10 NO MINVALUE NO MAXVALUE NO CYCLE;
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE SEQUENCE [catalog_hilo] START WITH 1 INCREMENT BY 10 NO MINVALUE NO MAXVALUE NO CYCLE;
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE SEQUENCE [catalog_type_hilo] START WITH 1 INCREMENT BY 10 NO MINVALUE NO MAXVALUE NO CYCLE;
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [Baskets] (
        [Id] int NOT NULL IDENTITY,
        [BuyerId] nvarchar(40) NOT NULL,
        CONSTRAINT [PK_Baskets] PRIMARY KEY ([Id])
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [CatalogBrands] (
        [Id] int NOT NULL,
        [Brand] nvarchar(100) NOT NULL,
        CONSTRAINT [PK_CatalogBrands] PRIMARY KEY ([Id])
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [CatalogTypes] (
        [Id] int NOT NULL,
        [Type] nvarchar(100) NOT NULL,
        CONSTRAINT [PK_CatalogTypes] PRIMARY KEY ([Id])
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [Orders] (
        [Id] int NOT NULL IDENTITY,
        [BuyerId] nvarchar(max) NULL,
        [OrderDate] datetimeoffset NOT NULL,
        [ShipToAddress_Street] nvarchar(180) NULL,
        [ShipToAddress_City] nvarchar(100) NULL,
        [ShipToAddress_State] nvarchar(60) NULL,
        [ShipToAddress_Country] nvarchar(90) NULL,
        [ShipToAddress_ZipCode] nvarchar(18) NULL,
        CONSTRAINT [PK_Orders] PRIMARY KEY ([Id])
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [BasketItems] (
        [Id] int NOT NULL IDENTITY,
        [UnitPrice] decimal(18,2) NOT NULL,
        [Quantity] int NOT NULL,
        [CatalogItemId] int NOT NULL,
        [BasketId] int NOT NULL,
        CONSTRAINT [PK_BasketItems] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_BasketItems_Baskets_BasketId] FOREIGN KEY ([BasketId]) REFERENCES [Baskets] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [Catalog] (
        [Id] int NOT NULL,
        [Name] nvarchar(50) NOT NULL,
        [Description] nvarchar(max) NULL,
        [Price] decimal(18,2) NOT NULL,
        [PictureUri] nvarchar(max) NULL,
        [CatalogTypeId] int NOT NULL,
        [CatalogBrandId] int NOT NULL,
        CONSTRAINT [PK_Catalog] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_Catalog_CatalogBrands_CatalogBrandId] FOREIGN KEY ([CatalogBrandId]) REFERENCES [CatalogBrands] ([Id]) ON DELETE CASCADE,
        CONSTRAINT [FK_Catalog_CatalogTypes_CatalogTypeId] FOREIGN KEY ([CatalogTypeId]) REFERENCES [CatalogTypes] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE TABLE [OrderItems] (
        [Id] int NOT NULL IDENTITY,
        [ItemOrdered_CatalogItemId] int NULL,
        [ItemOrdered_ProductName] nvarchar(50) NULL,
        [ItemOrdered_PictureUri] nvarchar(max) NULL,
        [UnitPrice] decimal(18,2) NOT NULL,
        [Units] int NOT NULL,
        [OrderId] int NULL,
        CONSTRAINT [PK_OrderItems] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_OrderItems_Orders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [Orders] ([Id]) ON DELETE NO ACTION
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE INDEX [IX_BasketItems_BasketId] ON [BasketItems] ([BasketId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE INDEX [IX_Catalog_CatalogBrandId] ON [Catalog] ([CatalogBrandId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE INDEX [IX_Catalog_CatalogTypeId] ON [Catalog] ([CatalogTypeId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    CREATE INDEX [IX_OrderItems_OrderId] ON [OrderItems] ([OrderId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111507_InitialModel'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20201202111507_InitialModel', N'8.0.2');
END;
GO

COMMIT;
GO

BEGIN TRANSACTION;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211026175614_FixBuyerId'
)
BEGIN
    DECLARE @var0 sysname;
    SELECT @var0 = [d].[name]
    FROM [sys].[default_constraints] [d]
    INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
    WHERE ([d].[parent_object_id] = OBJECT_ID(N'[Orders]') AND [c].[name] = N'BuyerId');
    IF @var0 IS NOT NULL EXEC(N'ALTER TABLE [Orders] DROP CONSTRAINT [' + @var0 + '];');
    EXEC(N'UPDATE [Orders] SET [BuyerId] = N'''' WHERE [BuyerId] IS NULL');
    ALTER TABLE [Orders] ALTER COLUMN [BuyerId] nvarchar(256) NOT NULL;
    ALTER TABLE [Orders] ADD DEFAULT N'' FOR [BuyerId];
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211026175614_FixBuyerId'
)
BEGIN
    DECLARE @var1 sysname;
    SELECT @var1 = [d].[name]
    FROM [sys].[default_constraints] [d]
    INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
    WHERE ([d].[parent_object_id] = OBJECT_ID(N'[Baskets]') AND [c].[name] = N'BuyerId');
    IF @var1 IS NOT NULL EXEC(N'ALTER TABLE [Baskets] DROP CONSTRAINT [' + @var1 + '];');
    ALTER TABLE [Baskets] ALTER COLUMN [BuyerId] nvarchar(256) NOT NULL;
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211026175614_FixBuyerId'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20211026175614_FixBuyerId', N'8.0.2');
END;
GO

COMMIT;
GO

BEGIN TRANSACTION;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211231093753_FixShipToAddress'
)
BEGIN
    DECLARE @var2 sysname;
    SELECT @var2 = [d].[name]
    FROM [sys].[default_constraints] [d]
    INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
    WHERE ([d].[parent_object_id] = OBJECT_ID(N'[Orders]') AND [c].[name] = N'ShipToAddress_ZipCode');
    IF @var2 IS NOT NULL EXEC(N'ALTER TABLE [Orders] DROP CONSTRAINT [' + @var2 + '];');
    EXEC(N'UPDATE [Orders] SET [ShipToAddress_ZipCode] = N'''' WHERE [ShipToAddress_ZipCode] IS NULL');
    ALTER TABLE [Orders] ALTER COLUMN [ShipToAddress_ZipCode] nvarchar(18) NOT NULL;
    ALTER TABLE [Orders] ADD DEFAULT N'' FOR [ShipToAddress_ZipCode];
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211231093753_FixShipToAddress'
)
BEGIN
    DECLARE @var3 sysname;
    SELECT @var3 = [d].[name]
    FROM [sys].[default_constraints] [d]
    INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
    WHERE ([d].[parent_object_id] = OBJECT_ID(N'[Orders]') AND [c].[name] = N'ShipToAddress_Street');
    IF @var3 IS NOT NULL EXEC(N'ALTER TABLE [Orders] DROP CONSTRAINT [' + @var3 + '];');
    EXEC(N'UPDATE [Orders] SET [ShipToAddress_Street] = N'''' WHERE [ShipToAddress_Street] IS NULL');
    ALTER TABLE [Orders] ALTER COLUMN [ShipToAddress_Street] nvarchar(180) NOT NULL;
    ALTER TABLE [Orders] ADD DEFAULT N'' FOR [ShipToAddress_Street];
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211231093753_FixShipToAddress'
)
BEGIN
    DECLARE @var4 sysname;
    SELECT @var4 = [d].[name]
    FROM [sys].[default_constraints] [d]
    INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
    WHERE ([d].[parent_object_id] = OBJECT_ID(N'[Orders]') AND [c].[name] = N'ShipToAddress_Country');
    IF @var4 IS NOT NULL EXEC(N'ALTER TABLE [Orders] DROP CONSTRAINT [' + @var4 + '];');
    EXEC(N'UPDATE [Orders] SET [ShipToAddress_Country] = N'''' WHERE [ShipToAddress_Country] IS NULL');
    ALTER TABLE [Orders] ALTER COLUMN [ShipToAddress_Country] nvarchar(90) NOT NULL;
    ALTER TABLE [Orders] ADD DEFAULT N'' FOR [ShipToAddress_Country];
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211231093753_FixShipToAddress'
)
BEGIN
    DECLARE @var5 sysname;
    SELECT @var5 = [d].[name]
    FROM [sys].[default_constraints] [d]
    INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
    WHERE ([d].[parent_object_id] = OBJECT_ID(N'[Orders]') AND [c].[name] = N'ShipToAddress_City');
    IF @var5 IS NOT NULL EXEC(N'ALTER TABLE [Orders] DROP CONSTRAINT [' + @var5 + '];');
    EXEC(N'UPDATE [Orders] SET [ShipToAddress_City] = N'''' WHERE [ShipToAddress_City] IS NULL');
    ALTER TABLE [Orders] ALTER COLUMN [ShipToAddress_City] nvarchar(100) NOT NULL;
    ALTER TABLE [Orders] ADD DEFAULT N'' FOR [ShipToAddress_City];
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20211231093753_FixShipToAddress'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20211231093753_FixShipToAddress', N'8.0.2');
END;
GO

COMMIT;
GO
GO
IF NOT EXISTS (SELECT 1 FROM [CatalogBrands])
BEGIN
    INSERT INTO [CatalogBrands] ([Id], [Brand]) VALUES
        (1, N'Azure'),
        (2, N'.NET'),
        (3, N'Visual Studio'),
        (4, N'SQL Server'),
        (5, N'Other');
END;
GO
IF NOT EXISTS (SELECT 1 FROM [CatalogTypes])
BEGIN
    INSERT INTO [CatalogTypes] ([Id], [Type]) VALUES
        (1, N'Mug'),
        (2, N'T-Shirt'),
        (3, N'Sheet'),
        (4, N'USB Memory Stick');
END;
GO
IF NOT EXISTS (SELECT 1 FROM [Catalog])
BEGIN
    INSERT INTO [Catalog] ([Id], [Name], [Description], [Price], [PictureUri], [CatalogTypeId], [CatalogBrandId]) VALUES
        (1, N'.NET Bot Black Sweatshirt', N'.NET Bot Black Sweatshirt', 19.50, N'http://catalogbaseurltobereplaced/images/products/1.png', 2, 2),
        (2, N'.NET Black & White Mug', N'.NET Black & White Mug', 8.50, N'http://catalogbaseurltobereplaced/images/products/2.png', 1, 2),
        (3, N'Prism White T-Shirt', N'Prism White T-Shirt', 12.00, N'http://catalogbaseurltobereplaced/images/products/3.png', 2, 5),
        (4, N'.NET Foundation Sweatshirt', N'.NET Foundation Sweatshirt', 12.00, N'http://catalogbaseurltobereplaced/images/products/4.png', 2, 2),
        (5, N'Roslyn Red Sheet', N'Roslyn Red Sheet', 8.50, N'http://catalogbaseurltobereplaced/images/products/5.png', 3, 5),
        (6, N'.NET Blue Sweatshirt', N'.NET Blue Sweatshirt', 12.00, N'http://catalogbaseurltobereplaced/images/products/6.png', 2, 2),
        (7, N'Roslyn Red T-Shirt', N'Roslyn Red T-Shirt', 12.00, N'http://catalogbaseurltobereplaced/images/products/7.png', 2, 5),
        (8, N'Kudu Purple Sweatshirt', N'Kudu Purple Sweatshirt', 8.50, N'http://catalogbaseurltobereplaced/images/products/8.png', 2, 5),
        (9, N'Cup<T> White Mug', N'Cup<T> White Mug', 12.00, N'http://catalogbaseurltobereplaced/images/products/9.png', 1, 5),
        (10, N'.NET Foundation Sheet', N'.NET Foundation Sheet', 12.00, N'http://catalogbaseurltobereplaced/images/products/10.png', 3, 2),
        (11, N'Cup<T> Sheet', N'Cup<T> Sheet', 8.50, N'http://catalogbaseurltobereplaced/images/products/11.png', 3, 2),
        (12, N'Prism White TShirt', N'Prism White TShirt', 12.00, N'http://catalogbaseurltobereplaced/images/products/12.png', 2, 5);
END;
GO

USE [Microsoft.eShopOnWeb.Identity];
GO
IF OBJECT_ID(N'[__EFMigrationsHistory]') IS NULL
BEGIN
    CREATE TABLE [__EFMigrationsHistory] (
        [MigrationId] nvarchar(150) NOT NULL,
        [ProductVersion] nvarchar(32) NOT NULL,
        CONSTRAINT [PK___EFMigrationsHistory] PRIMARY KEY ([MigrationId])
    );
END;
GO

BEGIN TRANSACTION;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetRoles] (
        [Id] nvarchar(450) NOT NULL,
        [Name] nvarchar(256) NULL,
        [NormalizedName] nvarchar(256) NULL,
        [ConcurrencyStamp] nvarchar(max) NULL,
        CONSTRAINT [PK_AspNetRoles] PRIMARY KEY ([Id])
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetUsers] (
        [Id] nvarchar(450) NOT NULL,
        [UserName] nvarchar(256) NULL,
        [NormalizedUserName] nvarchar(256) NULL,
        [Email] nvarchar(256) NULL,
        [NormalizedEmail] nvarchar(256) NULL,
        [EmailConfirmed] bit NOT NULL,
        [PasswordHash] nvarchar(max) NULL,
        [SecurityStamp] nvarchar(max) NULL,
        [ConcurrencyStamp] nvarchar(max) NULL,
        [PhoneNumber] nvarchar(max) NULL,
        [PhoneNumberConfirmed] bit NOT NULL,
        [TwoFactorEnabled] bit NOT NULL,
        [LockoutEnd] datetimeoffset NULL,
        [LockoutEnabled] bit NOT NULL,
        [AccessFailedCount] int NOT NULL,
        CONSTRAINT [PK_AspNetUsers] PRIMARY KEY ([Id])
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetRoleClaims] (
        [Id] int NOT NULL IDENTITY,
        [RoleId] nvarchar(450) NOT NULL,
        [ClaimType] nvarchar(max) NULL,
        [ClaimValue] nvarchar(max) NULL,
        CONSTRAINT [PK_AspNetRoleClaims] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_AspNetRoleClaims_AspNetRoles_RoleId] FOREIGN KEY ([RoleId]) REFERENCES [AspNetRoles] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetUserClaims] (
        [Id] int NOT NULL IDENTITY,
        [UserId] nvarchar(450) NOT NULL,
        [ClaimType] nvarchar(max) NULL,
        [ClaimValue] nvarchar(max) NULL,
        CONSTRAINT [PK_AspNetUserClaims] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_AspNetUserClaims_AspNetUsers_UserId] FOREIGN KEY ([UserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetUserLogins] (
        [LoginProvider] nvarchar(450) NOT NULL,
        [ProviderKey] nvarchar(450) NOT NULL,
        [ProviderDisplayName] nvarchar(max) NULL,
        [UserId] nvarchar(450) NOT NULL,
        CONSTRAINT [PK_AspNetUserLogins] PRIMARY KEY ([LoginProvider], [ProviderKey]),
        CONSTRAINT [FK_AspNetUserLogins_AspNetUsers_UserId] FOREIGN KEY ([UserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetUserRoles] (
        [UserId] nvarchar(450) NOT NULL,
        [RoleId] nvarchar(450) NOT NULL,
        CONSTRAINT [PK_AspNetUserRoles] PRIMARY KEY ([UserId], [RoleId]),
        CONSTRAINT [FK_AspNetUserRoles_AspNetRoles_RoleId] FOREIGN KEY ([RoleId]) REFERENCES [AspNetRoles] ([Id]) ON DELETE CASCADE,
        CONSTRAINT [FK_AspNetUserRoles_AspNetUsers_UserId] FOREIGN KEY ([UserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE TABLE [AspNetUserTokens] (
        [UserId] nvarchar(450) NOT NULL,
        [LoginProvider] nvarchar(450) NOT NULL,
        [Name] nvarchar(450) NOT NULL,
        [Value] nvarchar(max) NULL,
        CONSTRAINT [PK_AspNetUserTokens] PRIMARY KEY ([UserId], [LoginProvider], [Name]),
        CONSTRAINT [FK_AspNetUserTokens_AspNetUsers_UserId] FOREIGN KEY ([UserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE INDEX [IX_AspNetRoleClaims_RoleId] ON [AspNetRoleClaims] ([RoleId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [RoleNameIndex] ON [AspNetRoles] ([NormalizedName]) WHERE [NormalizedName] IS NOT NULL');
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE INDEX [IX_AspNetUserClaims_UserId] ON [AspNetUserClaims] ([UserId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE INDEX [IX_AspNetUserLogins_UserId] ON [AspNetUserLogins] ([UserId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE INDEX [IX_AspNetUserRoles_RoleId] ON [AspNetUserRoles] ([RoleId]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    CREATE INDEX [EmailIndex] ON [AspNetUsers] ([NormalizedEmail]);
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [UserNameIndex] ON [AspNetUsers] ([NormalizedUserName]) WHERE [NormalizedUserName] IS NOT NULL');
END;
GO

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20201202111612_InitialIdentityModel'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20201202111612_InitialIdentityModel', N'8.0.2');
END;
GO

COMMIT;
GO
GO
IF NOT EXISTS (SELECT 1 FROM [AspNetRoles] WHERE [NormalizedName] = N'ADMINISTRATORS')
    INSERT INTO [AspNetRoles] ([Id], [Name], [NormalizedName], [ConcurrencyStamp])
    VALUES (N'7e1b6d5a-3c1e-4a53-9f0e-2d1a0c6b7a01', N'Administrators', N'ADMINISTRATORS', N'7e1b6d5a-3c1e-4a53-9f0e-2d1a0c6b7a02');
GO
IF NOT EXISTS (SELECT 1 FROM [AspNetUsers] WHERE [NormalizedUserName] = N'DEMOUSER@MICROSOFT.COM')
    INSERT INTO [AspNetUsers] ([Id], [UserName], [NormalizedUserName], [Email], [NormalizedEmail], [EmailConfirmed], [PasswordHash], [SecurityStamp], [ConcurrencyStamp], [PhoneNumberConfirmed], [TwoFactorEnabled], [LockoutEnabled], [AccessFailedCount])
    VALUES (N'5b0f8c1e-6a52-4d0e-8b7c-3f4a1d9e2b11', N'demouser@microsoft.com', N'DEMOUSER@MICROSOFT.COM', N'demouser@microsoft.com', N'DEMOUSER@MICROSOFT.COM', 0, N'AQAAAAIAAYagAAAAEAaXYExgqpsU0/y++zPUujCcv2F6xAFMMcMyGu0cnoek53+x6KX0nh/kskGUi5YXWA==', N'3a9c2e71-5d84-4f06-a1b2-c7d8e9f01a21', N'3a9c2e71-5d84-4f06-a1b2-c7d8e9f01a22', 0, 0, 1, 0);
GO
IF NOT EXISTS (SELECT 1 FROM [AspNetUsers] WHERE [NormalizedUserName] = N'ADMIN@MICROSOFT.COM')
    INSERT INTO [AspNetUsers] ([Id], [UserName], [NormalizedUserName], [Email], [NormalizedEmail], [EmailConfirmed], [PasswordHash], [SecurityStamp], [ConcurrencyStamp], [PhoneNumberConfirmed], [TwoFactorEnabled], [LockoutEnabled], [AccessFailedCount])
    VALUES (N'9d4e7a20-1b3c-4c58-92aa-6e5f0b8d3c31', N'admin@microsoft.com', N'ADMIN@MICROSOFT.COM', N'admin@microsoft.com', N'ADMIN@MICROSOFT.COM', 0, N'AQAAAAIAAYagAAAAEPPAPxVdumyJN+sU03etbJroSK0gcSG8wNLjNwc0wrVAqSu2ypse3cBIMf2VFD1Apw==', N'8c1d4b92-7e63-4a15-b0f9-d2e3a4b5c611', N'8c1d4b92-7e63-4a15-b0f9-d2e3a4b5c612', 0, 0, 1, 0);
GO
IF NOT EXISTS (SELECT 1 FROM [AspNetUserRoles] WHERE [UserId] = N'9d4e7a20-1b3c-4c58-92aa-6e5f0b8d3c31')
    INSERT INTO [AspNetUserRoles] ([UserId], [RoleId]) VALUES (N'9d4e7a20-1b3c-4c58-92aa-6e5f0b8d3c31', N'7e1b6d5a-3c1e-4a53-9f0e-2d1a0c6b7a01');
GO

SELECT N'Microsoft.eShopOnWeb.CatalogDb' AS [database], (SELECT COUNT(*) FROM [Microsoft.eShopOnWeb.CatalogDb].[dbo].[Catalog]) AS [catalog_items], (SELECT COUNT(*) FROM [Microsoft.eShopOnWeb.CatalogDb].[dbo].[CatalogBrands]) AS [brands], (SELECT COUNT(*) FROM [Microsoft.eShopOnWeb.CatalogDb].[dbo].[CatalogTypes]) AS [types]
UNION ALL
SELECT N'Microsoft.eShopOnWeb.Identity', (SELECT COUNT(*) FROM [AspNetUsers]), (SELECT COUNT(*) FROM [AspNetRoles]), (SELECT COUNT(*) FROM [AspNetUserRoles]);
GO
