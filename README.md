# Nashville Housing: EDA & ETL
Standardized the Nashville housing dataset on a local PostgreSQL server.
- Built two consumption-ready tables by standardizing 56K+ raw housing records in PostgreSQL using the Bronze-Silver-Gold medallion method.
- Used self-joins and partitioned rows within a CTE to achieve 100% property address completeness, resolving 29 missing property addresses and deduplicating 104 records.

![Nashville Housing SQL](images/nashville-housing-sql.gif)
