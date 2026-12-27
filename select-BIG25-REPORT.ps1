# Import the SQLite module
# https://system.data.sqlite.org/index.html/doc/trunk/www/downloads-unsup.wiki
Add-Type -Path "C:\Program Files\System.Data.SQLite\2015\bin\System.Data.SQLite.dll"

# Path to the SQLite database file
$databasePath = Resolve-Path "mft.db3"

# SQL query to execute
$query = "SELECT *, FileSize / (1024 *1024) as 'MB' FROM files  ORDER BY FileSize DESC LIMIT 25;"

# Function to execute the query and return the results
function Execute-SQLiteQuery {
    param (
        [string]$databasePath,
        [string]$query
    )

    # Create a connection to the SQLite database
    $connectionString = "Data Source=$databasePath;Version=3;"
    $connection = New-Object System.Data.SQLite.SQLiteConnection
    $connection.ConnectionString = $connectionString
    $connection.Open

    # Create a command to execute the SQL query
    $command = $connection.CreateCommand()
    $command.CommandText = $query

    # Execute the query and load the results into a DataTable
    $adapter = New-Object System.Data.SQLite.SQLiteDataAdapter $command
    $dataTable = New-Object System.Data.DataTable
    $adapter.Fill($dataTable)

    # Close the connection
    $connection.Close()

    return $dataTable
}

# Execute the query and store the results
$results = Execute-SQLiteQuery -databasePath $databasePath -query $query

# Préparer les données pour le graphique
$data = $results | ForEach-Object {
    [PSCustomObject]@{
        Name = $_.filename
        Value = [math]::Round($_.MB, 2)
    }
}

# Convertir les données en format JSON
$jsonData = $data | ConvertTo-Json

# Importer le module
Install-Module -Name Dashimo -Scope CurrentUser
Import-Module Dashimo

# Créer le tableau de bord avec graphique en barre
$dashboard = New-HTML -TitleText "Graphique en Barre des Fichiers"

# Ajouter une section avec un graphique en barre
Add-HTMLSection -HeaderText "Taille des Fichiers en MB" -HTMLObject $dashboard {
    Add-HTMLChart -Type Bar -Data $data -HTMLObject $dashboard -Options @{
        title = @{ display = $true; text = "Taille des Fichiers (MB)" }
        scales = @{
            yAxes = @(@{
                ticks = @{
                    beginAtZero = $true
                }
            })
        }
    }
}

# Enregistrer le tableau de bord dans un fichier HTML
$dashboard | Out-HTML -FilePath "graphique.html"

# Ouvrir le fichier HTML généré
Start-Process "graphique.html"